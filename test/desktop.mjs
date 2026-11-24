import { app, dialog, Menu } from 'electron';
import assert from 'node:assert/strict';
import { mkdir, writeFile, readFile, rm } from 'node:fs/promises';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { setTimeout as delay } from 'node:timers/promises';
const root = fileURLToPath(new URL('../', import.meta.url));
const temp = mkdtempSync(path.join(tmpdir(), 'tikzdraw-test-'));
app.setPath('userData', path.join(temp, 'profile'));
let win,
  passed = 0;
app.whenReady().then(async () => {
  try {
    process.env.TIKZDRAW_TEST = '1';
    const { createWindow } = await import('../desktop/main.mjs');
    win = await createWindow({ show: false });
    const wc = win.webContents;
    const errors = [];
    wc.on('console-message', (event) => {
      if (event.level === 'error') errors.push(event.message);
    });
    const js = (code) => wc.executeJavaScript(code, true);
    const state = () => js('window.tikzDrawState');
    const click = async (selector) => {
      await js(`document.querySelector(${JSON.stringify(selector)}).click()`);
      await delay(60);
    };
    const pos = (x, y) =>
      js(
        `(()=>{const c=document.querySelector('#canvas'),r=c.getBoundingClientRect(),s=window.tikzDrawState.doc.page;return {x:Math.round(r.x+${x}/s.width*r.width),y:Math.round(r.y+${y}/s.height*r.height)}})()`,
      );
    const mouse = (type, p) => wc.sendInputEvent({ type, ...p, button: 'left', clickCount: 1 });
    const drag = async (a, b) => {
      const start = await pos(...a),
        end = await pos(...b);
      mouse('mouseDown', start);
      mouse('mouseMove', end);
      mouse('mouseUp', end);
      await delay(80);
    };
    const point = async (x, y) => {
      const p = await pos(x, y);
      mouse('mouseDown', p);
      mouse('mouseUp', p);
      await delay(60);
    };
    const check = async (name, fn) => {
      const start = performance.now();
      await fn();
      passed++;
      console.log(`[${passed}] ${name} (${Math.round(performance.now() - start)} ms)`);
    };
    await delay(200);
    await check('sandboxed window, local math renderer and blank document', async () => {
      assert.equal(wc.getLastWebPreferences().nodeIntegration, false);
      assert.equal(wc.getLastWebPreferences().sandbox, true);
      assert.equal(await js('typeof require'), 'undefined');
      assert.equal(await js('typeof katex.render'), 'function');
      assert.equal((await state()).doc.elements.length, 0);
      assert.equal(await js("document.querySelector('#palette').options.length"), 1);
      assert.equal(await js('document.querySelector(\'[data-tool="f-photon"]\').hidden'), true);
      assert.equal(Menu.getApplicationMenu().getMenuItemById('palette-circuit').checked, false);
    });
    await check('draw a line, undo and redo through native menu commands', async () => {
      await click('[data-tool="line"]');
      await drag([15, 20], [60, 45]);
      assert.equal((await state()).doc.elements.length, 1);
      assert.deepEqual((await state()).doc.elements[0].points, [
        { x: 15, y: 20 },
        { x: 60, y: 45 },
      ]);
      wc.send('command', 'undo');
      await delay(70);
      assert.equal((await state()).doc.elements.length, 0);
      wc.send('command', 'redo');
      await delay(70);
      assert.equal((await state()).doc.elements.length, 1);
    });
    await check('Bezier control handles change geometry and remain undoable', async () => {
      await click('[data-tool="bezier"]');
      await drag([70, 50], [120, 50]);
      await click('[data-tool="select"]');
      // Select the curve from the object list, then drag its first control handle.
      const id = (await state()).doc.elements.at(-1).id;
      await click(`[data-layer="${id}"]`);
      const before = (await state()).doc.elements.at(-1).points[1];
      await drag([before.x, before.y], [90, 70]);
      assert.deepEqual((await state()).doc.elements.at(-1).points[1], { x: 90, y: 70 });
      wc.send('command', 'undo');
      await delay(60);
      assert.deepEqual((await state()).doc.elements.at(-1).points[1], before);
    });
    await check('polyline clicks finish with Enter, math labels render with KaTeX', async () => {
      await click('[data-tool="polyline"]');
      await point(15, 70);
      await point(25, 85);
      await point(40, 70);
      wc.sendInputEvent({ type: 'keyDown', keyCode: 'Return' });
      wc.sendInputEvent({ type: 'keyUp', keyCode: 'Return' });
      await delay(100);
      assert.equal((await state()).doc.elements.at(-1).type, 'polyline');
      assert.equal((await state()).doc.elements.at(-1).points.length, 3);
      await click('[data-tool="math"]');
      await point(100, 25);
      assert.equal((await state()).doc.elements.at(-1).math, true);
      assert.ok(await js("!!document.querySelector('#canvas .katex')"));
      await js(
        `(()=>{const e=document.querySelector('#label-input');e.value='\\\\frac{a}{b}';e.dispatchEvent(new Event('change',{bubbles:true}));})()`,
      );
      assert.equal((await state()).doc.elements.at(-1).text, '\\frac{a}{b}');
    });
    await check('save, new and reopen use real IPC and preserve source exactly', async () => {
      const savePath = path.join(temp, 'roundtrip.tikzdraw');
      dialog.showSaveDialog = async () => ({ canceled: false, filePath: savePath });
      await click('[data-action="save"]');
      await delay(200);
      assert.equal((await state()).dirty, false);
      const before = await readFile(savePath, 'utf8');
      const oldSource = await js("document.querySelector('#source').textContent");
      wc.send('command', 'new');
      await delay(150);
      assert.equal((await state()).doc.elements.length, 0);
      dialog.showOpenDialog = async () => ({ canceled: false, filePaths: [savePath] });
      await click('[data-action="open"]');
      await delay(200);
      assert.deepEqual((await state()).doc, JSON.parse(before));
      assert.equal(await js("document.querySelector('#source').textContent"), oldSource);
    });
    await check(
      'rectangles, circles, ellipses and arcs draw and edit with physical units',
      async () => {
        for (const [type, a, b] of [
          ['rect', [10, 10], [30, 30]],
          ['circle', [75, 40], [85, 40]],
          ['ellipse', [100, 60], [140, 85]],
          ['arc', [70, 80], [85, 80]],
        ]) {
          await click(`[data-tool="${type}"]`);
          await drag(a, b);
          assert.equal((await state()).doc.elements.at(-1).type, type);
        }
        await click('[data-tool="select"]');
        const arc = (await state()).doc.elements.at(-1);
        await click(`[data-layer="${arc.id}"]`);
        await js(
          `(()=>{const e=document.querySelector('input[aria-label="終了角 / °"]');e.value='270';e.dispatchEvent(new Event('change'));})()`,
        );
        assert.equal((await state()).doc.elements.at(-1).endAngle, 270);
        await js(
          `(()=>{const e=document.querySelector('input[aria-label="線幅 / pt"]');e.value='1.5';e.dispatchEvent(new Event('change'));})()`,
        );
        assert.equal((await state()).doc.elements.at(-1).style.width, 1.5);
        await js(
          `(()=>{const e=document.querySelector('select[aria-label="矢印"]');e.value='end';e.dispatchEvent(new Event('change'));})()`,
        );
        assert.equal((await state()).doc.elements.at(-1).style.arrow, 'end');
        const circle = (await state()).doc.elements.find((e) => e.type === 'circle');
        await click(`[data-layer="${circle.id}"]`);
        await drag([75, 40], [80, 45]);
        const moved = (await state()).doc.elements.find((e) => e.id === circle.id);
        assert.deepEqual(moved.points, [
          { x: 80, y: 45 },
          { x: 90, y: 45 },
        ]);
      },
    );
    await check('multiple selection moves as one and keyboard nudges support undo', async () => {
      wc.send('command', 'select-all');
      await delay(60);
      const before = (await state()).doc.elements;
      wc.sendInputEvent({ type: 'keyDown', keyCode: 'Right' });
      wc.sendInputEvent({ type: 'keyUp', keyCode: 'Right' });
      await delay(90);
      const moved = (await state()).doc.elements;
      assert.equal(moved.length, before.length);
      for (let i = 0; i < moved.length; i++)
        assert.ok(Math.abs(moved[i].points[0].x - before[i].points[0].x - 0.2) < 0.0001);
      wc.send('command', 'undo');
      await delay(70);
      assert.deepEqual((await state()).doc.elements, before);
      // Commit these edits so subsequent canceled-open checks do not require an extra prompt.
      dialog.showSaveDialog = async () => ({
        canceled: false,
        filePath: path.join(temp, 'all-shapes.tikzdraw'),
      });
      await click('[data-action="save"]');
      await delay(100);
    });
    await check(
      'exported TikZ and TeX use the current document and native file selection',
      async () => {
        const tikzPath = path.join(temp, 'drawing.tikz');
        dialog.showSaveDialog = async () => ({ canceled: false, filePath: tikzPath });
        await click('[data-action="export-tikz"]');
        await delay(120);
        assert.match(await readFile(tikzPath, 'utf8'), /\\begin\{tikzpicture\}/);
        const texPath = path.join(temp, 'drawing.tex');
        dialog.showSaveDialog = async () => ({ canceled: false, filePath: texPath });
        wc.send('command', 'export-tex');
        await delay(120);
        assert.match(
          await readFile(texPath, 'utf8'),
          /\\documentclass\[border=3mm\]\{standalone\}/,
        );
      },
    );
    await check(
      'bad import, canceled save and canceled replacement preserve the drawing',
      async () => {
        const before = (await state()).doc;
        const broken = path.join(temp, 'broken.tikzdraw');
        await writeFile(broken, '{"format":"tikz-draw","version":999}');
        dialog.showOpenDialog = async () => ({ canceled: false, filePaths: [broken] });
        await click('[data-action="open"]');
        await delay(130);
        assert.deepEqual((await state()).doc, before);
        wc.send('command', 'select-all');
        await delay(50);
        wc.send('command', 'duplicate');
        await delay(100);
        assert.equal((await state()).dirty, true);
        dialog.showSaveDialog = async () => ({ canceled: true });
        wc.send('command', 'save-as');
        await delay(120);
        assert.equal((await state()).dirty, true);
        const count = (await state()).doc.elements.length;
        dialog.showMessageBoxSync = () => 2;
        wc.send('command', 'new');
        await delay(120);
        assert.equal((await state()).doc.elements.length, count);
        wc.send('command', 'undo');
        await delay(70);
        assert.deepEqual((await state()).doc, before);
      },
    );
    await check('sample canvas and all sidebars fit the desktop window', async () => {
      dialog.showMessageBoxSync = () => 1;
      await click('[data-action="sample"]');
      await delay(150);
      wc.send('command', 'zoom-fit');
      await delay(80);
      const data = await js(
        `(()=>{const a=document.querySelector('#canvas').getBoundingClientRect(),b=document.querySelector('#viewport').getBoundingClientRect(),s=document.querySelector('.statusbar').getBoundingClientRect();return {left:a.left>=b.left,top:a.top>=b.top,right:a.right<=b.right,bottom:a.bottom<=b.bottom,math:document.querySelectorAll('#canvas .katex').length,statusBottom:s.bottom,height:innerHeight}})()`,
      );
      assert.ok(data.left && data.top && data.right && data.bottom, JSON.stringify(data));
      assert.equal(data.math, 5);
      assert.ok(data.statusBottom <= data.height, JSON.stringify(data));
      await js("document.querySelector('#toast').classList.remove('visible')");
      await delay(250);
      await mkdir(path.join(root, 'test-output'), { recursive: true });
      await writeFile(path.join(root, 'test-output/desktop.png'), (await wc.capturePage()).toPNG());
    });
    await check(
      'typing an expression previews immediately and native Close respects pending edits',
      async () => {
        dialog.showSaveDialog = async () => ({
          canceled: false,
          filePath: path.join(temp, 'last-edit.tikzdraw'),
        });
        await click('[data-action="save"]');
        await delay(100);
        const label = (await state()).doc.elements.find((e) => e.type === 'text');
        await click(`[data-layer="${label.id}"]`);
        await js(
          `(()=>{const e=document.querySelector('#label-input');e.focus();e.value='z^3';e.dispatchEvent(new Event('input',{bubbles:true}));})()`,
        );
        assert.equal((await state()).doc.elements.find((e) => e.id === label.id).text, 'z^3');
        assert.equal(await js('document.activeElement.id'), 'label-input');
        let asked = 0;
        dialog.showMessageBoxSync = () => {
          asked++;
          return 2;
        };
        win.close();
        await delay(80);
        assert.equal(asked, 1);
        assert.equal(win.isDestroyed(), false);
        await click('[data-action="save"]');
        await delay(120);
        assert.equal(
          JSON.parse(await readFile(path.join(temp, 'last-edit.tikzdraw'), 'utf8')).elements.find(
            (e) => e.id === label.id,
          ).text,
          'z^3',
        );
      },
    );
    await check(
      'minimum supported window keeps controls and status inside the viewport',
      async () => {
        win.setSize(1060, 700);
        await delay(100);
        wc.send('command', 'zoom-fit');
        await delay(100);
        const metrics = await js(
          `({width:innerWidth,scrollWidth:document.documentElement.scrollWidth,statusBottom:document.querySelector('.statusbar').getBoundingClientRect().bottom,height:innerHeight})`,
        );
        assert.ok(
          metrics.scrollWidth <= metrics.width && metrics.statusBottom <= metrics.height,
          JSON.stringify(metrics),
        );
        await writeFile(
          path.join(root, 'test-output/desktop-small.png'),
          (await wc.capturePage()).toPNG(),
        );
      },
    );
    const setValue = async (label, value) => {
      await js(
        `(()=>{const e=document.querySelector('[aria-label='+${JSON.stringify(JSON.stringify(label))}+']');e.value=${JSON.stringify(value)};e.dispatchEvent(new Event('change',{bubbles:true}));})()`,
      );
      await delay(60);
    };
    await check(
      'optional palettes can be enabled independently and hidden without changing the drawing',
      async () => {
        win.setSize(1420, 920);
        await delay(100);
        wc.send('command', 'zoom-fit');
        await delay(60);
        const before = (await state()).doc;
        await click('[data-action="palette-options"]');
        await click('#enable-feynman');
        await click('[data-action="close-palettes"]');
        assert.equal(await js("!!document.querySelector('#palette option[value=feynman]')"), true);
        assert.equal(await js("!!document.querySelector('#palette option[value=circuit]')"), false);
        assert.equal(Menu.getApplicationMenu().getMenuItemById('palette-feynman').checked, true);
        assert.deepEqual((await state()).doc, before);
        await setValue('作図パレット', 'feynman');
        assert.equal(await js('document.querySelector(\'[data-tool="f-photon"]\').hidden'), false);
      },
    );
    await check(
      'FeynHand palette draws photons, curves, closed loops and editable vertices',
      async () => {
        await click('[data-tool="f-photon"]');
        await drag([15, 15], [55, 15]);
        let e = (await state()).doc.elements.at(-1);
        assert.equal(e.type, 'feynman');
        assert.equal(e.particle, 'photon');
        await setValue('運動量 / LaTeX', 'q');
        await setValue('粒子名 / LaTeX', '\\gamma');
        assert.equal((await state()).doc.elements.at(-1).momentum, 'q');
        await click('[data-tool="f-curve"]');
        await drag([65, 30], [105, 30]);
        e = (await state()).doc.elements.at(-1);
        assert.equal(e.type, 'feynman');
        assert.notEqual(e.points[1].y, e.points[0].y);
        await setValue('粒子の種類', 'anti fermion');
        assert.equal((await state()).doc.elements.at(-1).particle, 'anti fermion');
        await click('[data-tool="f-loop"]');
        await drag([125, 75], [135, 55]);
        e = (await state()).doc.elements.at(-1);
        assert.deepEqual(e.points[0], e.points[3]);
        await click('[data-tool="f-vertex"]');
        await point(125, 75);
        assert.equal((await state()).doc.elements.at(-1).type, 'vertex');
        await setValue('頂点の種類', 'ringdot');
        assert.equal((await state()).doc.elements.at(-1).vertexStyle, 'ringdot');
        assert.ok(
          (await js("document.querySelector('#source').textContent")).includes('\\begin{feynhand}'),
        );
      },
    );
    await check(
      'circuit palette edits component standard, labels, terminals and ground orientation',
      async () => {
        wc.send('command', 'toggle-palette-circuit');
        await delay(80);
        await setValue('作図パレット', 'circuit');
        await click('[data-tool="c-R"]');
        await drag([20, 80], [70, 80]);
        assert.equal((await state()).doc.elements.at(-1).component, 'R');
        await setValue('記号の規格', 'european');
        await setValue('部品名・値 / LaTeX', 'R_1');
        await setValue('電圧 / LaTeX', 'U');
        await setValue('電流 / LaTeX', 'I');
        await setValue('端子', '*-o');
        const e = (await state()).doc.elements.at(-1);
        assert.equal(e.standard, 'european');
        assert.equal(e.label, 'R_1');
        assert.equal(e.terminals, '*-o');
        assert.equal(e.current, 'I');
        await click('[data-tool="c-ground"]');
        await point(20, 80);
        await setValue('接地記号の向き', '90');
        assert.equal((await state()).doc.elements.at(-1).rotation, 90);
        await click('[data-tool="c-junction"]');
        await point(70, 80);
        assert.equal((await state()).doc.elements.at(-1).type, 'junction');
        const before = (await state()).doc;
        wc.send('command', 'toggle-palette-feynman');
        await delay(80);
        assert.deepEqual((await state()).doc, before);
        assert.equal(await js('document.querySelector(\'[data-tool="f-photon"]\').hidden'), true);
      },
    );
    await check('specialty figures round-trip through native project save and reopen', async () => {
      const file = path.join(temp, 'specials.tikzdraw');
      dialog.showSaveDialog = async () => ({ canceled: false, filePath: file });
      wc.send('command', 'save-as');
      await delay(150);
      const before = (await state()).doc;
      wc.send('command', 'new');
      await delay(90);
      dialog.showOpenDialog = async () => ({ canceled: false, filePaths: [file] });
      await click('[data-action="open"]');
      await delay(130);
      assert.deepEqual((await state()).doc, before);
    });
    await check(
      'opening TeX imports editable objects and saving never overwrites the TeX file',
      async () => {
        const source =
            '\\begin{circuitikz}[american]\\draw (0,0) to[R,l={$R_1$}] (4,0);\\end{circuitikz}',
          file = path.join(temp, 'import.tex');
        await writeFile(file, source);
        dialog.showOpenDialog = async () => ({ canceled: false, filePaths: [file] });
        await click('[data-action="open"]');
        await delay(130);
        assert.equal((await state()).doc.elements[0].component, 'R');
        assert.equal((await state()).dirty, true);
        let asked = 0;
        dialog.showSaveDialog = async () => {
          asked++;
          return { canceled: false, filePath: path.join(temp, 'import.tikzdraw') };
        };
        await click('[data-action="save"]');
        await delay(130);
        assert.equal(asked, 1);
        assert.equal(await readFile(file, 'utf8'), source);
      },
    );
    await check(
      'editing source updates actual components and coordinates and remains undoable',
      async () => {
        await click('[data-action="edit-source"]');
        await js(
          `(()=>{const e=document.querySelector('#source-editor');e.value=e.value.replace('to[R,','to[C,').replace('{$R_1$}','{$C_1$}');e.dispatchEvent(new Event('input',{bubbles:true}));})()`,
        );
        await click('[data-action="apply-source"]');
        assert.equal((await state()).doc.elements[0].component, 'C');
        assert.equal((await state()).doc.elements[0].label, 'C_1');
        wc.send('command', 'undo');
        await delay(70);
        assert.equal((await state()).doc.elements[0].component, 'R');
      },
    );
    await check(
      'unsupported source retains the old figure and editable draft; cancel and Close are safe',
      async () => {
        const before = (await state()).doc;
        await click('[data-action="edit-source"]');
        await js(
          `(()=>{const e=document.querySelector('#source-editor');e.value+='\\n\\\\foreach \\\\x in {1,2} {}';e.dispatchEvent(new Event('input',{bubbles:true}));})()`,
        );
        await click('[data-action="apply-source"]');
        assert.deepEqual((await state()).doc, before);
        assert.equal(await js("document.querySelector('#source-editor').hidden"), false);
        assert.ok(
          (await js("document.querySelector('#toast').textContent")).includes('読み込めません'),
        );
        let asked = 0;
        dialog.showMessageBoxSync = () => {
          asked++;
          return 2;
        };
        win.close();
        await delay(60);
        assert.equal(asked, 1);
        assert.equal(win.isDestroyed(), false);
        await click('[data-action="cancel-source"]');
        assert.deepEqual((await state()).doc, before);
        assert.equal((await state()).dirty, false);
      },
    );
    await check(
      'package examples and optional palettes display in the final desktop layout',
      async () => {
        dialog.showMessageBoxSync = () => 1;
        wc.send('command', 'toggle-palette-feynman');
        await delay(60);
        for (const kind of ['feynman', 'circuit']) {
          await setValue('作図パレット', kind);
          await click('[data-action="sample-current"]');
          await delay(100);
          await js("document.querySelector('#toast').classList.remove('visible')");
          await delay(220);
          await js(
            'new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)))',
          );
          await writeFile(
            path.join(root, `test-output/${kind}-desktop.png`),
            (await wc.capturePage()).toPNG(),
          );
          assert.ok(
            (await state()).doc.elements.some(
              (e) => e.type === (kind === 'feynman' ? 'feynman' : 'circuit'),
            ),
          );
        }
      },
    );
    await check(
      'hatch presets, color, physical spacing, width and custom angle edit real shapes',
      async () => {
        dialog.showMessageBoxSync = () => 1;
        wc.send('command', 'new');
        await delay(80);
        await setValue('作図パレット', 'basic');
        await click('[data-tool="rect"]');
        await drag([10, 10], [60, 45]);
        await setValue('塗り方式', 'pattern');
        const presets = [
          ['northeast', 'lines', 45],
          ['northwest', 'lines', -45],
          ['vertical', 'lines', 90],
          ['horizontal', 'lines', 0],
          ['grid', 'hatch', 0],
          ['crosshatch', 'hatch', 45],
        ];
        for (const [preset, kind, angle] of presets) {
          await setValue('ハッチの種類', preset);
          const p = (await state()).doc.elements[0].style.pattern;
          assert.equal(p.kind, kind);
          assert.equal(p.angle, angle);
        }
        await setValue('ハッチの色', '#cc4455');
        await setValue('角度 / °', '30');
        await setValue('ハッチ間隔 / mm', '3');
        await setValue('ハッチ線幅 / pt', '0.6');
        assert.deepEqual((await state()).doc.elements[0].style.pattern, {
          kind: 'hatch',
          color: '#cc4455',
          angle: 30,
          distance: 3,
          width: 0.6,
        });
        assert.ok(
          await js('document.querySelector(\'#elements rect[fill^="url(#fill-"]\')!==null'),
        );
        assert.ok(
          (await js("document.querySelector('#source').textContent")).includes(
            'Hatch[angle=30,distance=3mm,line width=0.6pt]',
          ),
        );
      },
    );
    await check('hatches survive native project saving and TeX export/import', async () => {
      const project = path.join(temp, 'hatches.tikzdraw'),
        tex = path.join(temp, 'hatches.tex');
      let expected = (await state()).doc.elements[0].style.pattern;
      dialog.showSaveDialog = async () => ({ canceled: false, filePath: project });
      await click('[data-action="save"]');
      await delay(100);
      wc.send('command', 'new');
      await delay(80);
      dialog.showOpenDialog = async () => ({ canceled: false, filePaths: [project] });
      await click('[data-action="open"]');
      await delay(100);
      assert.deepEqual((await state()).doc.elements[0].style.pattern, expected);
      dialog.showSaveDialog = async () => ({ canceled: false, filePath: tex });
      wc.send('command', 'export-tex');
      await delay(140);
      assert.ok((await readFile(tex, 'utf8')).includes('arrows.meta,patterns.meta'));
      dialog.showOpenDialog = async () => ({ canceled: false, filePaths: [tex] });
      await click('[data-action="open"]');
      await delay(100);
      assert.deepEqual((await state()).doc.elements[0].style.pattern, expected);
    });
    await check('switching to none or solid clears the hatch and undo restores it', async () => {
      const e = (await state()).doc.elements[0];
      await click(`[data-layer="${e.id}"]`);
      const expected = e.style.pattern;
      await setValue('塗り方式', 'none');
      assert.equal((await state()).doc.elements[0].style.pattern, undefined);
      wc.send('command', 'undo');
      await delay(70);
      assert.deepEqual((await state()).doc.elements[0].style.pattern, expected);
      await setValue('塗り方式', 'solid');
      assert.equal((await state()).doc.elements[0].style.pattern, undefined);
      assert.notEqual((await state()).doc.elements[0].style.fill, 'none');
      wc.send('command', 'undo');
      await delay(70);
      assert.deepEqual((await state()).doc.elements[0].style.pattern, expected);
    });
    await check(
      'source edits change hatch parameters and unsupported patterns leave the drawing intact',
      async () => {
        await click('[data-action="edit-source"]');
        await js(
          `(()=>{const e=document.querySelector('#source-editor');e.value=e.value.replace('angle=30,distance=3mm','angle=-30,distance=1.6mm');e.dispatchEvent(new Event('input',{bubbles:true}));})()`,
        );
        await click('[data-action="apply-source"]');
        assert.equal((await state()).doc.elements[0].style.pattern.angle, -30);
        assert.equal((await state()).doc.elements[0].style.pattern.distance, 1.6);
        const before = (await state()).doc;
        await click('[data-action="edit-source"]');
        await js(
          `(()=>{const e=document.querySelector('#source-editor');e.value=e.value.replace('pattern={Hatch[','pattern={Stars[');e.dispatchEvent(new Event('input',{bubbles:true}));})()`,
        );
        await click('[data-action="apply-source"]');
        assert.deepEqual((await state()).doc, before);
        assert.equal(await js("document.querySelector('#source-editor').hidden"), false);
        await click('[data-action="cancel-source"]');
      },
    );
    await check(
      'all hatch geometries display together with readable inspector settings',
      async () => {
        const { hatchExample } = await import('../core/examples-patterns.mjs'),
          { serializeDocument } = await import('../core/document.mjs');
        const file = path.join(temp, 'hatch-gallery.tikzdraw');
        await writeFile(file, serializeDocument(hatchExample()));
        dialog.showMessageBoxSync = () => 1;
        dialog.showOpenDialog = async () => ({ canceled: false, filePaths: [file] });
        await click('[data-action="open"]');
        await delay(100);
        await click('[data-tool="select"]');
        await click('[data-layer="hatch-1"]');
        if (await js("document.querySelector('#show-grid').checked")) await click('#show-grid');
        await js("document.querySelector('#toast').classList.remove('visible')");
        await delay(220);
        await js('new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)))');
        assert.equal((await state()).doc.elements.filter((e) => e.style.pattern).length, 6);
        await writeFile(
          path.join(root, 'test-output/hatches-desktop.png'),
          (await wc.capturePage()).toPNG(),
        );
      },
    );
    assert.deepEqual(errors, []);
    console.log(`PASS: ${passed} desktop integration checks`);
    await js('localStorage.clear()');
    win.destroy();
    await rm(temp, { recursive: true, force: true });
    app.exit(0);
  } catch (error) {
    console.error(error);
    if (win) {
      await mkdir(path.join(root, 'test-output'), { recursive: true });
      await writeFile(
        path.join(root, 'test-output/failure.png'),
        (await win.webContents.capturePage()).toPNG(),
      );
      win.destroy();
    }
    app.exit(1);
  }
});
