// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The parts of the panel, each in its states, drawn from the token variables by src/panel.js. Sample data only.
import * as T from '../src/panel.js';
import { demo, item, note } from './_demo.js';

export default { title: 'Parts' };
const S = T.SAMPLE;
const one = (lines) => T.panel(lines);

export const Tabs = {
  render: () => demo(
    item('Claude selected, a session feeds', one(T.header(S.header, 0))),
    item('Mac selected', one(T.header(S.header, 1))),
    item('with the Mac warning dot', one(T.header(S.header, 0, true))),
    item('Mac selected, with the warning dot', one(T.header(S.header, 1, true))),
    item('Settings selected', one(T.header(S.header, 2))),
    item('a press held on the selected tab', one(T.header(S.header, 0, false, { pressed: 0 }))),
    item('between sessions', one(T.header('As of 13:05, last Claude Code session', 0))),
  ) + note('Line one is the updated line, dim. The rule in accent across the full width. The selected tab is inverted on the accent and bold; the others are text, white under the pointer. On the selected tab the warning dot takes warning-on-accent. A press shows the accent at a quarter, on the selected tab its ink at a quarter, until the button comes up.'),
};

export const SectionSwitch = {
  name: 'Section switch',
  render: () => demo(item('Models, Projects, Sessions selected', one([T.subTabs(0), T.subTabs(1), T.subTabs(2)])))
    + note('The selected sub tab is inverted on bold with the ink on bold; keys m, p and s switch it.'),
};

export const Bars = {
  render: () => {
    const b = (n, u, e, o) => T.L([T.P(' '), T.barPiece(T.bar(n, u, e, o)), T.P(` ${u}%`)]);
    return demo(
      item('36 cells: ahead 45 of 55, on pace 57 of 55, over pace 61 of 55, stale', one([b(36, 45, 54.96), b(36, 57, 54.96), b(36, 61, 54.96, { over: true }), b(36, 61, 54.96, { stale: true })])),
      item('24 cells, plain, in the row hues', one(['magenta', 'yellow', 'cyan', 'green', 'blue', 'blue2', 'proc-white'].map((h, i) => b(24, 70 - i * 9, null, { hue: h, plain: true })))),
      item('20 cells: a week', one([T.week(S.weeks[0]), T.week(S.weeks[1]), T.week(S.weeks[3])])),
    ) + note('Full cells and one eighth block for the remainder. The notch stands at the elapsed share in bold; the fill goes coral past it when over pace. Stale: the fill in the track colour on a track at 35%, the notch dim.');
  },
};

export const WindowSection = {
  name: 'Window section',
  render: () => demo(
    item('weekly, over pace', one(T.windowSection(S.weekly))),
    item('weekly, ahead', one(T.windowSection(S.weeklyAhead))),
    item('5h window, ahead', one(T.windowSection(S.five))),
    item('weekly, stale, as of 13:05', one(T.windowSection(S.weeklyStale))),
    item('weekly at its limit', one(T.windowSection(S.weeklyLimit))),
    item('three hours into the week: too early to project', one([...T.windowSection(S.weeklyEarly), T.L([]), ...T.windowSection(S.fiveEarly)])),
  ) + note('Before 5% of a window has passed, only Over pace projects; the other states say too early to project. At 100% the pace lines give way to limit reached and the reset. A stale bar fills in the stale fill on its faint track.'),
};

export const OpenSessions = {
  name: 'Open sessions',
  render: () => demo(
    item('two open sessions, hover either line of a session', one(T.sessionRows(S.sessions))),
    item('the second session under the pointer, its tooltip open', one([T.L([]), T.L([]), ...T.sessionRows(S.sessions, { hoverRow: 1, tipOpen: true })])),
    item('before the first reply', one(T.sessionRows([{ name: 'workspace', model: 'Fable 5.1', waiting: true }]))),
    item('none open', one(T.sessionRows([]))),
  ) + note('A blank line between sessions. The name line and the bar line are one row: either one highlights both, and the tooltip takes the lines above the row, never the row itself.'),
};

export const Rows = {
  name: 'Rows and chips',
  render: () => demo(
    item('models, 7 days', one(T.tokens(0))),
    item('projects, 7 days, first row under the pointer, its tooltip open', one(T.tokens(1, { hoverRow: 0, tipOpen: true }))),
    item('sessions, today', one(T.tokens(2))),
    item('processes by CPU, a selected row', one(S.rows.processes.map((r, i) => T.row(r, { selected: i === 0 })))),
  ) + note('Name column 14 cells, one space, a 24 cell plain bar in the family hue, two spaces, the figure right aligned in 5 cells. The chips under the rows are dim, in brackets, and each names its window: the list price and the subagent share say "7 days" in every section, also under sessions, where the rows are of today (0.1.20); the totals line (today, 7 days, 30 days) closes the section, dim.'),
};

export const Weeks = {
  render: () => demo(item('week over week, the current week so far', one([T.L([T.P(' '), T.P('Week over week', 'bold')]), ...S.weeks.map(T.week)]))),
};

export const MemoryGrid = {
  name: 'Memory grid',
  render: () => demo(item('25.5 of 36 GB, pressure normal, swap 0.9 GB', one(T.memGrid(S.memory))))
    + note('20 by 10 cells: used in accent, free in dimmer, swap in warning from the end. Each glyph sits in a two cell box.'),
};

export const MacBars = {
  name: 'Mac bars',
  render: () => demo(item('CPU, GPU, battery', one([...T.macBar('CPU', S.mac.cpu, [S.mac.cpuLine]), T.L([]), ...T.macBar('GPU', S.mac.gpu, ['device utilisation']), T.L([]),
    ...T.macBar('Battery', S.mac.battery, [S.mac.battery1, S.mac.battery2])])),
    item('battery health macOS does not call normal', one(T.macBar('Battery', S.mac.battery, [S.mac.battery1, S.mac.battery2Other])))),
};

export const SettingsRows = {
  name: 'Settings rows',
  render: () => demo(
    item('off, on, click to toggle', one([...T.cbRow('Mac figures in the bar', false), ...T.cbRow('List price equivalent', true, ['tokens at list prices, not the plan price'])])),
    item('a link under a row', one(T.cbRow('Nudge at 80% and before the 5h end', true, [{ link: 'Notifications are off in System Settings' }]))),
    item('the settings tab, the nudge row under the pointer, the keyboard on the second row', one(T.settingsTab({ hover: true, focus: true }))),
  ) + note('The bracket checkbox, a label after it, a dim explanation indented under the label. The focus ring is a 1 pt accent outline outside the control. Under Reopen, the Open sessions in pop-up; Copy a problem report carries a copy mark.'),
};

export const Keyboard = {
  name: 'Keyboard focus',
  render: () => demo(
    item('the keyboard moved the focus: the ring on the second row, Space, Return or Enter presses it', one(T.settingsTab({ focus: true }))),
    item('after a click in the panel, or a new open: no ring, the focus kept; the first Space or Return, or after a new open the first arrow, only brings the ring back, the next presses or moves', one(T.settingsTab({ hover: true }))),
  ) + note('Down and Up move the focus through the controls and key figures, Left and Right along a line. A click or closing the panel hides the ring and keeps the focus, so nothing the user cannot see is pressed (0.1.20, spec 24.73). A held Space, Return or Enter presses once and its repeats do nothing; a held arrow repeats (0.1.20, spec 24.74). After a new open the first arrow also only shows the ring where the focus is, scrolled into view, and the next one moves (0.1.21, spec 25.50).'),
};

// Grammar.hookRow (GrammarHook.swift), row for row: Install while an entry is missing and a folder can take it, Remove while one is there
// or may be (a settings.json it cannot read), then the blocked line or else the error, and the remove.sh note under them.
const dim = (text, indent = 5) => T.wrap(text, T.CELLS.popover + 1 - indent).map((x) => T.L([T.P(' '.repeat(indent)), T.P(x, 'dim')]));
const act = (label) => T.L([T.P(' '), T.P(label, 'text', { action: label })], { hover: true });
const installRows = (target, o = {}) => [act('Install the status line entry'), ...dim(target),
  ...(o.scriptMissing ? dim('the hook script is gone, Install puts it back') : []), ...(o.slower ? dim('your status line then refreshes every 5 s') : [])];
const removeRows = () => [act('Remove the status line entry'), ...dim('puts back what statusLine held before')];
const ONE = 'one entry in ~/.claude/settings.json';
const MANY = 'one entry in each of ~/.claude, ~/.claude-work';

export const StatusLineEntry = {
  name: 'Status line entry',
  render: () => demo(
    item('not installed, one settings folder', one(installRows(ONE))),
    item('not installed, several settings folders', one(installRows(MANY))),
    item('the hook script is gone, your own refresh interval is slower', one(installRows(ONE, { scriptMissing: true, slower: true }))),
    item('installed: Remove puts back what was there', one(removeRows())),
    item('several folders, installed in some: both rows', one([...installRows(MANY), ...removeRows()])),
    item('Install failed: settings.json is not valid JSON, the file named once', one([...installRows(ONE), ...dim('Could not install the entry: settings.json is not valid JSON')])),
    item('Install or Remove found settings.json changed in between', one([...installRows(ONE), ...dim('Could not install the entry: settings.json changed while tokenpanda was editing it and was left as it is; click again')])),
    item('Remove blocked: settings.json is not valid JSON and still holds the entry, said before any click', one([...removeRows(), ...dim('settings.json is not valid JSON; fix the file, then click Remove')])),
    item('Remove blocked: a folder on the way to settings.json cannot be opened', one([...removeRows(), ...dim('cannot open ~/.claude, on the way to settings.json; allow access, then click Remove')])),
    item('Remove blocked: settings.json cannot be read', one([...removeRows(), ...dim('settings.json cannot be read: Permission denied; fix the file, then click Remove')])),
    item('Remove blocked with several settings folders: the folder first, Install names only the folder it can reach', one([...installRows('one entry in ~/.claude-work/settings.json'), ...removeRows(), ...dim('~/.claude: cannot open ~/.claude, on the way to settings.json; allow access, then click Remove')])),
    item('an error from another settings folder shows under the blocked line', one([...installRows('one entry in ~/.claude-work/settings.json'), ...removeRows(), ...dim('~/.claude: settings.json is not valid JSON; fix the file, then click Remove'), ...dim('Could not install the entry: ~/.claude-work: cannot write settings.json: You don\u2019t have permission')])),
    item('a ~/.claude that links into a closed folder names that folder', one([...removeRows(), ...dim('cannot open ~/vault, on the way to settings.json; allow access, then click Remove')])),
    item('remove.sh could not be written', one([...removeRows(), ...dim('Could not write remove.sh, so brew uninstall --zap cannot put your status line back: You don\u2019t have permission')])),
  ) + note('A settings.json that may still hold the entry but cannot be read keeps Remove offered, with no Install row for it, and the line under Remove says why before any click: the cause and "fix the file", or the first folder on the way that cannot be opened and "allow access". After a refused Remove that line stands in for the error when the error met the same folder, so the cause is said once; an error from another settings folder shows under it as well. Install names only the folders it can reach and goes on past one that fails. A settings folder that links into a closed folder names that folder. The hook script and the saved entry stay so a later zap or Remove can still take it out. The line goes once the block clears: the panel reads settings.json again at each feed tick and each open. An error names settings.json once. Remove\'s dim line is its help, not a VoiceOver stop of its own (0.1.21, spec 25.53, 25.67, 25.68, 25.70).'),
};

export const Tooltip = {
  render: () => {
    const r = S.rows.models[0];
    return demo(
      item('readout, open', one([T.L([]), T.L([]), T.row(r, { tipOpen: true })])),
      item('session figure, left aligned, above its row', one([T.L([]), T.L([]), ...T.sessionRows(S.sessions.slice(0, 1), { hoverRow: 0, tipOpen: true }).slice(1)])),
    ) + note('The box ground, text in the default colour, one cell of padding each side, above the row. A tooltip wider than the panel breaks at its double spaces.');
  },
};

export const MenuBarItem = {
  name: 'Menu bar item',
  render: () => {
    const I = S.items;
    const states = [['normal, ahead', I.normal], ['over pace, semibold', I.over], ['stale, half strength', I.stale], ['weekly limit, x x', I.weekly],
      ['5h limit, - -', I.five], ['Mac warning', I.warn], ['with the Mac figure', I.mac], ['no figures yet', I.none]];
    return ['dark', 'light'].map((bar) => demo(...states.map(([label, st]) => item(`${label}, ${bar} bar`, T.item(st, bar))))).join('')
      + note('The panda as a 7 by 7 pixel mark, a 5 pt gap, the weekly percentage in SF with tabular digits. Monochrome: a template image the OS inks for the menu bar.');
  },
};

export const NudgeBanner = {
  name: 'Nudge banner',
  render: () => demo(...S.nudges.map(([t, b], i) => item(i === 0 ? 'at 80%' : 'before the 5h end', T.banner(t, b))))
    + note('The macOS notification banner as the OS draws it, no icon. The texts are NudgeRules with the sample.'),
};
