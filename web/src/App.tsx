import { useEffect, useMemo, useState } from 'react';
import { collection, onSnapshot, query, where } from 'firebase/firestore';
import { IMMUTABLE_DEMO_BUILDING, IMMUTABLE_DEMO_RECEIPTS } from './data/demoBuilding';
import { initFirebaseContext, type FirebaseContext } from './services/firebase';
import { generateExecutiveBrief, type ExecutiveBriefResult } from './services/hybridAI';
import { buildMeterTSVs, buildPropertyCSV, downloadCSV } from './services/espmExport';
import type { EBEWEBuilding, PrivacyReceipt } from './types/ebewe';

export default function App() {
  const [fb, setFb] = useState<FirebaseContext | null>(null);
  const [workspaceCode, setWorkspaceCode] = useState('la-ebewe-demo');
  const [buildings, setBuildings] = useState<EBEWEBuilding[]>([IMMUTABLE_DEMO_BUILDING]);
  const [receipts, setReceipts] = useState<PrivacyReceipt[]>(IMMUTABLE_DEMO_RECEIPTS);
  const [selectedId, setSelectedId] = useState<string>(IMMUTABLE_DEMO_BUILDING.id);
  const [brief, setBrief] = useState<ExecutiveBriefResult | null>(null);
  const [briefLoading, setBriefLoading] = useState(false);
  const [copiedBanner, setCopiedBanner] = useState<string | null>(null);

  useEffect(() => {
    void initFirebaseContext().then(setFb);
  }, []);

  useEffect(() => {
    if (!fb?.configured || !fb.db) return;

    const buildingsQ = query(
      collection(fb.db, 'buildings'),
      where('workspaceCode', '==', workspaceCode)
    );
    const unsubBuildings = onSnapshot(buildingsQ, (snap) => {
      const remote = snap.docs.map((d) => d.data() as EBEWEBuilding);
      if (remote.length > 0) {
        setBuildings(remote);
        setSelectedId((prev) => (remote.some((b) => b.id === prev) ? prev : remote[0].id));
      } else {
        setBuildings([IMMUTABLE_DEMO_BUILDING]);
        setSelectedId(IMMUTABLE_DEMO_BUILDING.id);
      }
    });

    const receiptsQ = query(
      collection(fb.db, 'privacyReceipts'),
      where('workspaceCode', '==', workspaceCode)
    );
    const unsubReceipts = onSnapshot(receiptsQ, (snap) => {
      const remote = snap.docs.map((d) => d.data() as PrivacyReceipt);
      setReceipts(remote.length > 0 ? remote : IMMUTABLE_DEMO_RECEIPTS);
    });

    return () => {
      unsubBuildings();
      unsubReceipts();
    };
  }, [fb, workspaceCode]);

  const activeBuilding = useMemo(
    () => buildings.find((b) => b.id === selectedId) ?? buildings[0] ?? IMMUTABLE_DEMO_BUILDING,
    [buildings, selectedId]
  );

  const buildingReceipts = useMemo(
    () => receipts.filter((r) => r.buildingId === activeBuilding.id),
    [receipts, activeBuilding.id]
  );

  const meterTSVs = useMemo(() => buildMeterTSVs(activeBuilding), [activeBuilding]);

  async function handleGenerateBrief() {
    setBriefLoading(true);
    const res = await generateExecutiveBrief(
      fb?.app ?? null,
      fb?.cloudModelName ?? 'gemini-4-neon',
      activeBuilding
    );
    setBrief(res);
    setBriefLoading(false);
  }

  function handleCopy(label: string, text: string) {
    void navigator.clipboard.writeText(text);
    setCopiedBanner(`Copied ${label} to clipboard.`);
    setTimeout(() => setCopiedBanner(null), 2500);
  }

  return (
    <div className="min-h-screen bg-slate-950 text-slate-100">
      <header className="border-b border-slate-800 bg-slate-900/80 px-6 py-4">
        <div className="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-4">
          <div>
            <h1 className="text-xl font-bold tracking-tight text-white">
              Wattwalk LA EBEWE Desktop Filing Desk
            </h1>
            <p className="text-xs text-slate-400">
              iOS Field Walk + Chrome Gemini Nano 4 / Firebase AI Logic ({fb?.cloudModelName ?? 'gemini-4-neon'}) Companion
            </p>
          </div>
          <div className="flex items-center gap-3">
            <span
              className={`rounded-full px-3 py-1 text-xs font-semibold ${
                fb?.configured
                  ? 'bg-emerald-500/15 text-emerald-300'
                  : 'bg-amber-500/15 text-amber-300'
              }`}
            >
              {fb?.configured ? 'Firestore Live Sync' : 'Local Demo Preview (No web/.env.local)'}
            </span>
            <input
              value={workspaceCode}
              onChange={(e) => setWorkspaceCode(e.target.value)}
              placeholder="Workspace code"
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-1.5 text-xs text-slate-200"
            />
          </div>
        </div>
      </header>

      <main className="mx-auto grid max-w-7xl gap-6 p-6 lg:grid-cols-12">
        {/* Portfolio Sidebar */}
        <aside className="space-y-3 lg:col-span-4">
          <div className="flex items-center justify-between">
            <h2 className="text-sm font-semibold uppercase tracking-wider text-slate-400">
              Synced Portfolio ({buildings.length})
            </h2>
            <button
              onClick={() => {
                setBuildings([IMMUTABLE_DEMO_BUILDING]);
                setReceipts(IMMUTABLE_DEMO_RECEIPTS);
                setSelectedId(IMMUTABLE_DEMO_BUILDING.id);
              }}
              className="rounded-md border border-slate-700 px-2.5 py-1 text-xs text-slate-300 hover:bg-slate-800"
            >
              Load Judge Demo
            </button>
          </div>

          {buildings.map((b) => (
            <button
              key={b.id}
              onClick={() => setSelectedId(b.id)}
              className={`w-full rounded-xl border p-4 text-left transition ${
                b.id === activeBuilding.id
                  ? 'border-blue-500 bg-slate-900'
                  : 'border-slate-800 bg-slate-900/40 hover:border-slate-700'
              }`}
            >
              <div className="flex items-center justify-between gap-2">
                <span className="font-semibold text-white">{b.buildingName}</span>
                <span className="rounded bg-blue-500/15 px-2 py-0.5 text-[11px] font-medium text-blue-300">
                  {b.updatedByPlatform === 'ios' ? 'iOS Synced' : b.updatedByPlatform}
                </span>
              </div>
              <div className="mt-1 font-mono text-xs text-slate-400">
                LADBS ID: {b.normalizedBuildingID} · ZIP {b.postalCode}
              </div>
              <div className="mt-2 flex gap-2 text-xs">
                <span className={b.blockerCount === 0 ? 'text-emerald-400' : 'text-rose-400'}>
                  {b.blockerCount} blockers
                </span>
                <span className="text-amber-400">{b.warningCount} warnings</span>
              </div>
            </button>
          ))}
        </aside>

        {/* Main Building Desk */}
        <section className="space-y-6 lg:col-span-8">
          {copiedBanner && (
            <div className="rounded-lg border border-emerald-500/40 bg-emerald-500/10 px-4 py-2 text-xs font-medium text-emerald-300">
              {copiedBanner}
            </div>
          )}

          {/* 1. Chrome Hybrid AI Executive Brief */}
          <div className="rounded-xl border border-slate-800 bg-slate-900 p-5">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <h2 className="text-base font-bold text-white">
                  Chrome Hybrid AI Executive Compliance Brief
                </h2>
                <p className="text-xs text-slate-400">
                  Uses firebase/ai InferenceMode.PREFER_ON_DEVICE (Chrome Gemini Nano 4 -&gt; {fb?.cloudModelName ?? 'gemini-4-neon'})
                </p>
              </div>
              <button
                onClick={handleGenerateBrief}
                disabled={briefLoading}
                className="rounded-lg bg-blue-600 px-4 py-2 text-xs font-semibold text-white hover:bg-blue-500 disabled:opacity-50"
              >
                {briefLoading ? 'Generating...' : 'Generate Executive Brief'}
              </button>
            </div>

            {brief && (
              <div className="mt-4 space-y-2 rounded-lg border border-slate-800 bg-slate-950 p-4">
                <div className="flex flex-wrap items-center gap-2">
                  <span
                    className={`rounded-full px-2.5 py-0.5 text-xs font-semibold ${
                      brief.inferenceSource === 'ON_DEVICE'
                        ? 'bg-emerald-500/15 text-emerald-300'
                        : 'bg-blue-500/15 text-blue-300'
                    }`}
                  >
                    {brief.inferenceSource} · {brief.modelLabel} · {brief.latencyMs}ms
                  </span>
                </div>
                <pre className="whitespace-pre-wrap font-sans text-sm text-slate-200">
                  {brief.text}
                </pre>
                {brief.note && <p className="text-xs text-slate-400">{brief.note}</p>}
              </div>
            )}
          </div>

          {/* 2. Walkthrough Cross-Check Findings */}
          <div className="rounded-xl border border-slate-800 bg-slate-900 p-5">
            <h2 className="text-base font-bold text-white">
              gemini-4-neon Walkthrough Cross-Check Findings
            </h2>
            {activeBuilding.crossCheckAudit ? (
              <div className="mt-3 space-y-3">
                <p className="text-xs text-slate-300">
                  {activeBuilding.crossCheckAudit.overallSummary}
                </p>
                {activeBuilding.crossCheckAudit.findings.map((f) => (
                  <div
                    key={f.id}
                    className="rounded-lg border border-slate-800 bg-slate-950 p-3"
                  >
                    <div className="flex items-center justify-between gap-2">
                      <span
                        className={`rounded-full px-2 py-0.5 text-[11px] font-bold uppercase ${
                          f.category === 'verified'
                            ? 'bg-emerald-500/15 text-emerald-300'
                            : f.category === 'upgraded'
                              ? 'bg-blue-500/15 text-blue-300'
                              : 'bg-amber-500/20 text-amber-300'
                        }`}
                      >
                        {f.category.replace(/_/g, ' ')}
                      </span>
                      {f.videoTimestamp && (
                        <span className="font-mono text-xs text-slate-400">
                          @ {f.videoTimestamp}
                        </span>
                      )}
                    </div>
                    <h3 className="mt-1 text-sm font-semibold text-white">{f.title}</h3>
                    <p className="text-xs text-slate-400">{f.detail}</p>
                  </div>
                ))}
              </div>
            ) : (
              <p className="mt-2 text-xs text-slate-400">
                No walkthrough cross-check uploaded yet from iOS.
              </p>
            )}
          </div>

          {/* 3. Append-Only Privacy Receipt Audit Log */}
          <div className="rounded-xl border border-slate-800 bg-slate-900 p-5">
            <h2 className="text-base font-bold text-white">
              Append-Only Tenant Privacy Receipts (ONLY_ON_DEVICE · 0B Raw PII Sent to Cloud)
            </h2>
            <div className="mt-3 space-y-3">
              {buildingReceipts.length === 0 ? (
                <p className="text-xs text-slate-400">No tenant PII receipts recorded yet.</p>
              ) : (
                buildingReceipts.map((r) => (
                  <div
                    key={r.id}
                    className="rounded-lg border border-purple-500/30 bg-purple-950/20 p-3"
                  >
                    <div className="flex items-center justify-between">
                      <span className="text-sm font-semibold text-purple-200">
                        {r.documentLabel}
                      </span>
                      <span className="rounded-full bg-purple-500/20 px-2.5 py-0.5 text-xs font-semibold text-purple-300">
                        {r.bytesSentToCloud}B Raw PII to Cloud
                      </span>
                    </div>
                    <p className="mt-1 text-xs text-slate-300">{r.redactedSummary}</p>
                    <p className="mt-2 font-mono text-[11px] text-slate-400">
                      Scrubbed: {r.scrubbedNamesCount} names · {r.scrubbedPhonesCount} phones ·{' '}
                      {r.scrubbedEmailsCount} emails · {r.scrubbedAccountDigitsCount} accounts
                    </p>
                  </div>
                ))
              )}
            </div>
          </div>

          {/* 4. Desktop ESPM Filing Desk */}
          <div className="rounded-xl border border-slate-800 bg-slate-900 p-5">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <h2 className="text-base font-bold text-white">Desktop ESPM Filing Desk</h2>
              <button
                onClick={() =>
                  downloadCSV(
                    `ESPM_Property_${activeBuilding.normalizedBuildingID}.csv`,
                    buildPropertyCSV(activeBuilding)
                  )
                }
                className="rounded-lg border border-slate-700 px-3 py-1.5 text-xs font-semibold text-slate-200 hover:bg-slate-800"
              >
                Download Property CSV
              </button>
            </div>

            <div className="mt-3 space-y-2">
              {meterTSVs.map((m) => (
                <div
                  key={m.title}
                  className="flex items-center justify-between rounded-lg border border-slate-800 bg-slate-950 px-3 py-2"
                >
                  <div>
                    <div className="text-xs font-semibold text-slate-200">{m.title}</div>
                    <div className="text-[11px] text-slate-400">{m.rowCount} billing periods</div>
                  </div>
                  <button
                    onClick={() => handleCopy(m.title, m.tsv)}
                    className="rounded bg-emerald-600 px-3 py-1 text-xs font-semibold text-white hover:bg-emerald-500"
                  >
                    Copy TSV
                  </button>
                </div>
              ))}
            </div>

            <div className="mt-4 flex flex-wrap gap-3 text-xs">
              <a
                href="https://ladbsservices2.lacity.org/EBEWE"
                target="_blank"
                rel="noreferrer"
                className="text-blue-400 underline"
              >
                LADBS EBEWE Portal ($64.66 Fee)
              </a>
              <a
                href="https://portfoliomanager.energystar.gov/"
                target="_blank"
                rel="noreferrer"
                className="text-blue-400 underline"
              >
                EPA Portfolio Manager
              </a>
              <a
                href={`https://dbs.lacity.gov/benchmarking${activeBuilding.reportingYear}`}
                target="_blank"
                rel="noreferrer"
                className="text-blue-400 underline"
              >
                LADBS Data Request ({activeBuilding.reportingYear})
              </a>
            </div>
          </div>
        </section>
      </main>
    </div>
  );
}
