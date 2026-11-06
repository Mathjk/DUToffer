const fs = require('fs');
const os = require('os');
const path = require('path');
const assert = require('assert/strict');
const ts = require('typescript');
const root = path.resolve(__dirname, '..');
const source = path.join(root, 'entry/src/main/ets');
const sandbox = fs.mkdtempSync(path.join(os.tmpdir(), 'dutoffer-refresh-'));
const modules = new Map();
const prefs = new Map();
const nativeDate = Date;
let clock = Date.parse('2026-11-06T02:00:00Z');
class TestDate extends Date {
  constructor(...args) { super(...(args.length ? args : [clock])); }
  static now() { return clock; }
}
let nextTimer = 1;
const timers = new Map();
function setTimer(fn, ms) {
  const id = nextTimer++;
  if (ms < 10000) {
    queueMicrotask(fn);
  } else {
    timers.set(id, { fn, at: clock + ms });
  }
  return id;
}
function advance(ms) {
  clock += ms;
  for (const [id, t] of timers) {
    if (t.at <= clock) { timers.delete(id); t.fn(); }
  }
}
async function flush() { for (let i = 0; i < 25; i++) await Promise.resolve(); }
function deferred() {
  let resolve, reject;
  const promise = new Promise((a, b) => { resolve = a; reject = b; });
  return { promise, resolve, reject };
}
let responseQueue = [], requestCount = 0, destroyed = 0, requestUrls = [], failRename = false;
const kits = {
  '@kit.AbilityKit': {},
  '@kit.PerformanceAnalysisKit': { hilog: { info() {}, error() {} } },
  '@kit.ArkData': { preferences: { getPreferences: async () => ({
    get: async (k, d) => prefs.get(k) ?? d,
    put: async (k, v) => prefs.set(k, v), flush: async () => {}
  }) } },
  '@kit.FormKit': { formProvider: { reloadAllForms: async () => {} },
    FormExtensionAbility: class {}, formBindingData: { createFormBindingData: x => x } },
  '@kit.ArkTS': { util: { TextDecoder: { create: () => ({ decodeToString: b => Buffer.from(b).toString('utf8') }) } } },
  '@kit.CoreFileKit': { fileIo: {
    OpenMode: { READ_ONLY: fs.constants.O_RDONLY, READ_WRITE: fs.constants.O_RDWR, CREATE: fs.constants.O_CREAT, TRUNC: fs.constants.O_TRUNC },
    accessSync: fs.existsSync, openSync: (p, f) => ({ fd: fs.openSync(p, f) }), statSync: fs.fstatSync,
    readSync: (fd, b) => fs.readSync(fd, Buffer.from(b)), writeSync: fs.writeSync,
    closeSync: f => fs.closeSync(f.fd), unlinkSync: fs.unlinkSync,
    renameSync: (a, b) => { if (failRename) throw Error('disk failure'); fs.renameSync(a, b); }
  } },
  '@kit.NetworkKit': { http: { RequestMethod: { POST: 1 }, createHttp: () => ({
    request: async (url, options) => {
      requestCount++; requestUrls.push(url);
      assert.equal(options.header['content-type'], 'application/x-www-form-urlencoded; charset=UTF-8');
      const next = responseQueue.shift();
      if (next instanceof Error) throw next;
      assert.notEqual(next, undefined, 'unexpected HTTP request');
      return await next;
    }, destroy: () => { destroyed++; }
  }) } },
  '@kit.CalendarKit': {}
};
function load(name) {
  const file = path.resolve(source, name.endsWith('.ets') ? name : name + '.ets');
  if (modules.has(file)) return modules.get(file);
  const exports = {}; modules.set(file, exports);
  const code = ts.transpileModule(fs.readFileSync(file, 'utf8').replace('@Observed', ''), {
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
  }).outputText;
  new Function('require', 'exports', 'setTimeout', 'clearTimeout', 'Date', code)(
    n => n.startsWith('@kit.') ? kits[n] : load(path.resolve(path.dirname(file), n)),
    exports, setTimer, id => timers.delete(id), TestDate);
  return exports;
}
const model = load('model/EventModel');
const types = load('model/SchoolApiTypes');
const normalizer = load('model/SchoolEventNormalizer');
const { EventRepository } = load('model/EventRepository');
const { SchoolApiClient } = load('model/SchoolApiClient');
const { SchoolEventCollector } = load('model/SchoolEventCollector');
const { EventListViewModel, RefreshResult, LoadState } = load('viewmodel/EventListViewModel');
const { isFutureEvent } = load('utils/FormatUtil');
function event(id = 'talk:one') {
  const e = new model.CareerEvent();
  e.id = id; e.title = id; e.date = '2026-11-06'; e.startAt = '2026-11-06T12:00:00+08:00';
  e.endAt = '2026-11-06T14:00:00+08:00'; e.detailStatus = 'ok'; return e;
}
function payload(title = 'current') {
  const p = new model.EventsPayload(); p.events = [event()]; p.events[0].title = title;
  p.generatedAt = new TestDate().toISOString(); p.lastSuccessAt = p.generatedAt;
  p.windowStart = '2026-11-01'; p.windowEnd = '2026-11-21'; p.syncStatus = 'ok'; return p;
}
function collected(title) {
  const p = payload(title); return { events: p.events, generatedAt: p.generatedAt,
    window: { start: p.windowStart, end: p.windowEnd }, syncStatus: 'ok', fetchedCount: 1,
    detailFailures: 0, detailSkipped: 0 };
}
function context(name) {
  const filesDir = path.join(sandbox, name); fs.mkdirSync(filesDir);
  const seed = Buffer.from(model.serializeEventsPayload(payload('bundled')));
  return { filesDir, resourceManager: { getRawFileContent: async () => seed, getRawFileContentSync: () => seed } };
}
function viewModel(loadEvents) {
  const vm = new EventListViewModel(); vm.events = [event()];
  vm.repo = { loadEvents, loadFavSignatures: async () => ({}) }; return vm;
}
const results = [];
async function test(name, fn) {
  try { await fn(); results.push({ name, passed: true }); console.log('PASS', name); }
  catch (e) { results.push({ name, passed: false, error: e.stack }); console.error('FAIL', name, e.stack); }
}
(async () => {
  await test('all refresh callers share one request and receive the real outcome', async () => {
    const pending = deferred(); let calls = 0;
    const vm = viewModel(() => { calls++; return pending.promise; });
    const first = vm.refresh(); const second = vm.refresh();
    assert.equal(vm.isRefreshing, true); assert.equal(calls, 1);
    pending.resolve({ payload: payload(), networkFailed: false, partial: false, fromCache: false });
    assert.deepEqual(await Promise.all([first, second]), [RefreshResult.UPDATED, RefreshResult.UPDATED]);
    assert.equal(vm.isRefreshing, false); assert.equal(vm.loadState, LoadState.SUCCESS);
  });
  await test('cooldown has a specific countdown and starts when a slow sync finishes', async () => {
    const pending = deferred(); let calls = 0;
    const vm = viewModel(() => { calls++; return pending.promise; });
    const task = vm.refresh(); advance(75000);
    pending.resolve({ payload: payload(), networkFailed: false, partial: false }); await task;
    assert.equal(await vm.refresh(), RefreshResult.COOLDOWN);
    assert.match(vm.refreshMessage(RefreshResult.COOLDOWN), /60 秒/); assert.equal(calls, 1);
    advance(61000); assert.equal(await vm.refresh(), RefreshResult.UPDATED); assert.equal(calls, 2);
  });
  await test('failed sync resets the spinner and permits an immediate retry', async () => {
    const vm = viewModel(async () => { throw Error('timeout'); });
    assert.equal(await vm.refresh(), RefreshResult.OFFLINE); assert.equal(vm.isRefreshing, false);
    vm.repo.loadEvents = async () => ({ payload: payload(), networkFailed: false, partial: false });
    assert.equal(await vm.refresh(), RefreshResult.UPDATED); assert.equal(vm.isOffline, false);
  });
  await test('foreground during initialization cannot start a second premature sync', async () => {
    let calls = 0; const vm = viewModel(async () => { calls++; }); vm.initializing = true;
    await vm.refreshIfNeeded(); assert.equal(await vm.refresh(), RefreshResult.INITIALIZING); assert.equal(calls, 0);
  });
  await test('an expired bundled window does not consume the initial date selection', () => {
    const vm = new EventListViewModel();
    const stale = payload(); stale.windowStart = '2026-09-01'; stale.windowEnd = '2026-09-21';
    vm.applyPayload(stale, true); assert.equal(vm.selectedDate, '');
    vm.applyPayload(payload(), false); assert.equal(vm.selectedDate, '2026-11-06');
  });
  await test('partial result keeps its exact count and the next full sync clears it', async () => {
    const p = payload(); p.syncStatus = 'partial'; p.detailFailures = 4;
    const vm = viewModel(async () => ({ payload: p, networkFailed: false, partial: true }));
    assert.equal(await vm.refresh(), RefreshResult.PARTIAL); assert.match(vm.refreshMessage(RefreshResult.PARTIAL), /4 场/);
    vm.repo.loadEvents = async () => ({ payload: payload(), networkFailed: false, partial: false });
    advance(61000); await vm.refresh(); assert.equal(vm.isPartial, false); assert.equal(vm.partialDetailCount, 0);
  });
  await test('repository coalesces requests and preserves cache if a new write fails', async () => {
    const ctx = context('atomic'); const repo = new EventRepository(ctx); const pending = deferred(); let calls = 0;
    repo.collector = { collect: async () => { calls++; return pending.promise; }, cancel() {} };
    const a = repo.loadEvents(), b = repo.loadEvents(); await flush();
    assert.equal(calls, 1); pending.resolve(collected('first')); await Promise.all([a, b]);
    const old = fs.readFileSync(path.join(ctx.filesDir, 'events_cache.json'), 'utf8'); failRename = true;
    repo.collector = { collect: async () => collected('unsaved'), cancel() {} };
    const next = await repo.loadEvents(); assert.equal(next.payload.events[0].title, 'unsaved');
    assert.equal(fs.readFileSync(path.join(ctx.filesDir, 'events_cache.json'), 'utf8'), old); failRename = false;
  });
  await test('timeout cancels the old collection and a late result cannot overwrite a newer cache', async () => {
    const ctx = context('timeout'); const repo = new EventRepository(ctx); const late = deferred(); let cancelled = 0;
    repo.collector = { collect: () => late.promise, cancel() { cancelled++; } };
    const old = repo.loadEvents(); const rejection = assert.rejects(old, /timed out/); await flush();
    advance(150001); await rejection; assert.equal(cancelled, 1); assert.equal(repo.refreshing, null);
    repo.collector = { collect: async () => collected('newest'), cancel() {} }; await repo.loadEvents();
    late.resolve(collected('stale')); await flush();
    assert.equal(repo.loadCachedPayload().events[0].title, 'newest');
  });
  await test('cancelled HTTP cannot retry or accept a late response and destroys once', async () => {
    const client = new SchoolApiClient(); client.beginCollection(); const pending = deferred();
    responseQueue = [pending.promise]; const before = requestCount, beforeDestroyed = destroyed;
    const task = client.post('/test', {}); const rejection = assert.rejects(task, /cancel/);
    await flush(); client.cancel(); pending.resolve({ responseCode: 200, result: '{}' }); await rejection;
    assert.equal(requestCount - before, 1); assert.equal(destroyed - beforeDestroyed, 1);
    assert.equal(client.hasTimeRemaining(), false);
  });
  await test('rate limit stops subsequent requests without a retry storm', async () => {
    const client = new SchoolApiClient(); client.beginCollection(); responseQueue = [{ responseCode: 429, result: '' }];
    const before = requestCount; await assert.rejects(client.post('/test', {}));
    await assert.rejects(client.post('/test', {})); assert.equal(requestCount - before, 1);
  });
  await test('online talk uses the real talk endpoint while preserving legacy other IDs', async () => {
    const item = types.parseTimelineItem({ id: 'online', type: '空宣', title: '空中宣讲', startTimeFormat: '2026-11-06', startTimexs: '19:00' });
    const client = new SchoolApiClient(); responseQueue = [{ responseCode: 200, result: JSON.stringify({ state: 1, object: { recruitmentFair: { title: '空中宣讲', content: '<p>介绍</p>' } } }) }];
    const detail = await client.fetchDetail(item); assert.match(requestUrls.at(-1), /recruitmentFair\/ajax_show$/);
    const e = normalizer.normalizeEvent(item, detail, null, new TestDate().toISOString());
    assert.equal(e.id, 'other:online'); assert.equal(e.detailStatus, 'ok'); assert.equal(e.description, '介绍');
  });
  await test('collector handles online talks without a false partial warning', async () => {
    const collector = new SchoolEventCollector(); const item = types.parseTimelineItem({ id: 'online', type: '空宣', startTimeFormat: '2026-11-06' });
    collector.client.fetchAllListings = async () => ({ list: [item], count: 1 });
    responseQueue = [{ responseCode: 200, result: JSON.stringify({ state: 1, object: { recruitmentFair: { title: 'online' } } }) }];
    const out = await collector.collect([], []); assert.equal(out.syncStatus, 'ok'); assert.equal(out.detailFailures, 0);
  });
  await test('removed events stay available in history but cannot be upcoming calendar/widget entries', () => {
    const gone = event(); gone.availability = 'missing'; assert.equal(isFutureEvent(gone), false);
    const ctx = context('widget'), p = payload(); p.events.push(gone);
    fs.writeFileSync(path.join(ctx.filesDir, 'events_cache.json'), model.serializeEventsPayload(p));
    const Form = load('entryformability/EntryFormAbility').default, f = new Form(); f.context = ctx;
    const data = f.onAddForm({}); assert.equal(data.todayCount, 1);
  });
  const reportDir = path.join(root, 'artifacts/checks');
  fs.mkdirSync(reportDir, { recursive: true });
  fs.writeFileSync(path.join(reportDir, 'regression-results.json'), JSON.stringify(results, null, 2));
  console.log(`${results.filter(r => r.passed).length}/${results.length} passed`);
  if (results.some(r => !r.passed)) process.exitCode = 1;
  const tempRoot = fs.realpathSync(os.tmpdir());
  const target = fs.realpathSync(sandbox);
  assert.ok(target.startsWith(tempRoot + path.sep) && path.basename(target).startsWith('dutoffer-refresh-'));
  fs.rmSync(target, { recursive: true, force: true });
})();
