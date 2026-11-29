import { useEffect, useMemo, useState } from 'react';
import { collection, onSnapshot, query, where } from 'firebase/firestore';
import { IMMUTABLE_DEMO_BUILDING, IMMUTABLE_DEMO_RECEIPTS } from './data/demoBuilding';
import { initFirebaseContext, type FirebaseContext } from './services/firebase';
import { generateExecutiveBrief, type ExecutiveBriefResult } from './services/hybridAI';
import { buildMeterTSVs, buildPropertyCSV, downloadCSV } from './services/espmExport';
import type { EBEWEBuilding, PrivacyReceipt } from './types/ebewe';

function WattwalkLogo({ size = 36 }: { size?: number }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 64 64"
      fill="none"
      xmlns="http://www.w3.org/2000/svg"
      className="shrink-0"
      aria-label="Wattwalk Logo"
    >
      <rect width="64" height="64" rx="14" fill="#0D2240" />
      <rect x="6" y="6" width="52" height="52" rx="10" stroke="#14B88A" strokeWidth="4.5" />
      <path
        d="M16 21L24.5 44L32 26.5L39.5 44L48 21"
        stroke="#FFFFFF"
        strokeWidth="5.2"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  );
}

function ComplianceRing({ passed, total = 17, size = 48 }: { passed: number; total?: number; size?: number }) {
  const clamped = Math.max(0, Math.min(total, passed));
  const strokeWidth = 4.5;
  const radius = (size - strokeWidth) / 2;
  const circumference = 2 * Math.PI * radius;
  const progress = total > 0 ? clamped / total : 0;
  const dashOffset = circumference * (1 - progress);
  const strokeColor = clamped >= total ? '#14B88A' : progress >= 0.75 ? '#3B82F6' : '#F59E0B';

  return (
    <div className="relative inline-flex shrink-0 items-center justify-center" style={{ width: size, height: size }}>
      <svg width={size} height={size} className="-rotate-90">
        <circle
          cx={size / 2}
          cy={size / 2}
          r={radius}
          fill="none"
          stroke="rgba(148, 163, 184, 0.16)"
          strokeWidth={strokeWidth}
        />
        <circle
          cx={size / 2}
          cy={size / 2}
          r={radius}
          fill="none"
          stroke={strokeColor}
          strokeWidth={strokeWidth}
          strokeDasharray={circumference}
          strokeDashoffset={dashOffset}
          strokeLinecap="round"
          className="transition-all duration-500"
        />
      </svg>
      <div className="absolute inset-0 flex flex-col items-center justify-center leading-none">
        <span className="text-xs font-bold text-white tabular-nums">{clamped}</span>
        <span className="font-mono text-[9px] text-slate-400">/{total}</span>
      </div>
    </div>
  );
}

function formatBriefLines(text: string): string[] {
  return text
    .split('\n')
    .map((line) => line.trim())
    .filter((line) => line.length > 0);
}

export default function App() {
  const [fb, setFb] = useState<FirebaseContext | null>(null);
  const [workspaceCode, setWorkspaceCode] = useState('la-ebewe-demo');
  const [buildings, setBuildings] = useState<EBEWEBuilding[]>([IMMUTABLE_DEMO_BUILDING]);
  const [receipts, setReceipts] = useState<PrivacyReceipt[]>(IMMUTABLE_DEMO_RECEIPTS);
  const [selectedId, setSelectedId] = useState<string>(IMMUTABLE_DEMO_BUILDING.id);
  const [brief, setBrief] = useState<ExecutiveBriefResult | null>(null);
  const [briefLoading, setBriefLoading] = useState(false);
  const [copiedKey, setCopiedKey] = useState<string | null>(null);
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

  const meterSummaries = useMemo(() => {
    const map = new Map<
      string,
      { totalUsage: number; unit: string; multiplier: number; provider: string }
    >();
    for (const entry of activeBuilding.billEntries.filter((e) => !e.isExcludedSewerOrFire)) {
      const key = `${entry.provider} | ${entry.meterNumber}`;
      const existing = map.get(key);
      if (existing) {
        existing.totalUsage += entry.usage;
      } else {
        map.set(key, {
          totalUsage: entry.usage,
          unit: entry.unit,
          multiplier: entry.multiplier,
          provider: entry.provider,
        });
      }
    }
    return map;
  }, [activeBuilding.billEntries]);

  const gatesCompleted = useMemo(() => {
    let count = 0;
    if (activeBuilding.checklist.ladbsRegistrationFeePaid) count += 1;
    if (
      activeBuilding.checklist.espmWholeBuildingMetersAssociated &&
      activeBuilding.checklist.espmDataQualityCheckerPassed
    ) {
      count += 1;
    }
    if (activeBuilding.checklist.ladbsDataRequestTransmitted) count += 1;
    return count;
  }, [activeBuilding.checklist]);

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

  function handleCopy(key: string, label: string, text: string) {
    void navigator.clipboard.writeText(text);
    setCopiedKey(key);
    setCopiedBanner(`Copied ${label} to clipboard.`);
    setTimeout(() => {
      setCopiedKey((prev) => (prev === key ? null : prev));
      setCopiedBanner((prev) => (prev === `Copied ${label} to clipboard.` ? null : prev));
    }, 2400);
  }

  const activePassedRules = Math.max(
    0,
    17 - activeBuilding.blockerCount - activeBuilding.warningCount
  );

  return (
    <div className="min-h-screen text-slate-100">
      {/* Sticky Precision Header */}
      <header className="sticky top-0 z-30 border-b border-slate-800/80 bg-[#081322]/90 backdrop-blur-xl">
        <div className="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-4 px-6 py-3.5">
          <div className="flex items-center gap-3.5">
            <WattwalkLogo size={38} />
            <div>
              <div className="flex items-center gap-2">
                <h1 className="text-lg font-extrabold tracking-tight text-white">Wattwalk</h1>
                <span className="rounded-md border border-emerald-500/30 bg-emerald-500/10 px-2 py-0.5 font-mono text-[10px] font-bold uppercase tracking-wider text-emerald-300">
                  LA EBEWE Filing Desk
                </span>
              </div>
              <p className="text-xs text-slate-400">
                iOS Field Walk + Chrome Gemini Nano 4 / Firebase AI Logic (
                <span className="font-mono text-slate-300">
                  {fb?.cloudModelName ?? 'gemini-4-neon'}
                </span>
                )
              </p>
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-2.5">
            <span
              className={`inline-flex items-center gap-2 rounded-full border px-3 py-1 text-xs font-semibold ${
                fb?.configured
                  ? 'border-emerald-500/30 bg-emerald-500/10 text-emerald-300'
                  : 'border-amber-500/30 bg-amber-500/10 text-amber-300'
              }`}
            >
              <span
                className={`h-2 w-2 rounded-full ${
                  fb?.configured ? 'bg-emerald-400 shadow-[0_0_8px_#34d399]' : 'bg-amber-400'
                }`}
              />
              {fb?.configured ? 'Firestore Live Sync' : 'Local Demo Preview'}
            </span>

            <label className="flex items-center gap-2 rounded-lg border border-slate-700/80 bg-[#0D1C31] px-2.5 py-1.5 text-xs">
              <span className="font-mono text-[10px] font-semibold uppercase tracking-wider text-slate-400">
                Workspace
              </span>
              <input
                value={workspaceCode}
                onChange={(e) => setWorkspaceCode(e.target.value)}
                placeholder="la-ebewe-demo"
                className="w-32 bg-transparent font-mono text-xs font-semibold text-white focus:outline-none"
              />
            </label>
          </div>
        </div>
      </header>

      <main className="mx-auto grid max-w-7xl gap-6 px-6 py-6 lg:grid-cols-12">
        {/* Left Rail: Synced Portfolio + Hybrid Architecture Legend */}
        <aside className="space-y-4 lg:col-span-4">
          <div className="flex items-center justify-between">
            <h2 className="font-mono text-[11px] font-bold uppercase tracking-widest text-slate-400">
              Synced Portfolio ({buildings.length})
            </h2>
            <button
              onClick={() => {
                setBuildings([IMMUTABLE_DEMO_BUILDING]);
                setReceipts(IMMUTABLE_DEMO_RECEIPTS);
                setSelectedId(IMMUTABLE_DEMO_BUILDING.id);
                setBrief(null);
              }}
              className="rounded-lg border border-slate-700/80 bg-[#0F1F36] px-2.5 py-1 text-xs font-semibold text-slate-200 transition hover:border-emerald-500/40 hover:text-emerald-300"
            >
              Load Judge Demo
            </button>
          </div>

          <div className="space-y-3">
            {buildings.map((b) => {
              const isSelected = b.id === activeBuilding.id;
              const passed = Math.max(0, 17 - b.blockerCount - b.warningCount);
              return (
                <button
                  key={b.id}
                  onClick={() => {
                    setSelectedId(b.id);
                    setBrief(null);
                  }}
                  className={`group w-full rounded-2xl border p-4 text-left transition-all ${
                    isSelected
                      ? 'border-emerald-500/50 bg-[#0F2138] shadow-[0_8px_30px_rgba(0,0,0,0.28)]'
                      : 'border-slate-800/90 bg-[#0C192C]/80 hover:border-slate-700 hover:bg-[#0F1F36]'
                  }`}
                >
                  <div className="flex items-start justify-between gap-3">
                    <div className="min-w-0">
                      <div className="flex flex-wrap items-center gap-1.5">
                        <span className="rounded bg-slate-800/90 px-1.5 py-0.5 font-mono text-[10px] font-bold text-slate-200">
                          {b.normalizedBuildingID}
                        </span>
                        <span className="rounded bg-blue-500/15 px-1.5 py-0.5 text-[10px] font-semibold text-blue-300">
                          {b.updatedByPlatform === 'ios' ? 'iOS Synced' : b.updatedByPlatform}
                        </span>
                      </div>
                      <div className="mt-1.5 truncate text-sm font-bold text-white">
                        {b.buildingName}
                      </div>
                      <div className="mt-0.5 truncate text-xs text-slate-400">
                        {b.address}, LA {b.postalCode}
                      </div>
                    </div>
                    <ComplianceRing passed={passed} size={44} />
                  </div>

                  <div className="mt-3 flex flex-wrap items-center gap-2 border-t border-slate-800/80 pt-2.5 text-[11px] font-semibold">
                    <span
                      className={`rounded-full px-2 py-0.5 ${
                        b.blockerCount === 0
                          ? 'bg-emerald-500/15 text-emerald-300'
                          : 'bg-rose-500/15 text-rose-300'
                      }`}
                    >
                      {b.blockerCount} blockers
                    </span>
                    <span className="rounded-full bg-amber-500/15 px-2 py-0.5 text-amber-300">
                      {b.warningCount} warnings
                    </span>
                    <span className="ml-auto font-mono text-[10px] text-slate-400 tabular-nums">
                      {b.cbcGrossSqFt.toLocaleString()} sf
                    </span>
                  </div>
                </button>
              );
            })}
          </div>

          {/* Hybrid AI Routing Architecture Key */}
          <div className="rounded-2xl border border-slate-800/90 bg-[#0C192C]/80 p-4">
            <h3 className="font-mono text-[10px] font-bold uppercase tracking-widest text-slate-400">
              Hybrid AI Routing Policy
            </h3>
            <div className="mt-3 space-y-2.5 text-xs">
              <div className="flex items-start gap-2.5">
                <span className="mt-1 h-2 w-2 shrink-0 rounded-full bg-emerald-400" />
                <div>
                  <div className="font-semibold text-emerald-300">PREFER_ON_DEVICE ($0)</div>
                  <p className="text-[11px] text-slate-400">
                    Apple Foundation Models on iOS and Chrome Gemini Nano 4 on desktop.
                  </p>
                </div>
              </div>
              <div className="flex items-start gap-2.5">
                <span className="mt-1 h-2 w-2 shrink-0 rounded-full bg-violet-400" />
                <div>
                  <div className="font-semibold text-violet-300">ONLY_ON_DEVICE (0B Cloud)</div>
                  <p className="text-[11px] text-slate-400">
                    Tenant lease & CISR PII scrubbing locked strictly on-device.
                  </p>
                </div>
              </div>
              <div className="flex items-start gap-2.5">
                <span className="mt-1 h-2 w-2 shrink-0 rounded-full bg-blue-400" />
                <div>
                  <div className="font-semibold text-blue-300">
                    ONLY_IN_CLOUD ({fb?.cloudModelName ?? 'gemini-4-neon'})
                  </div>
                  <p className="text-[11px] text-slate-400">
                    Walkthrough video cross-check, 6-page PDF parsing, and DQC server templates.
                  </p>
                </div>
              </div>
            </div>
          </div>
        </aside>

        {/* Right Command Desk */}
        <section className="space-y-5 lg:col-span-8">
          {copiedBanner && (
            <div className="flex items-center gap-2 rounded-xl border border-emerald-500/40 bg-emerald-500/15 px-4 py-2.5 text-xs font-semibold text-emerald-200 shadow-lg">
              <span className="h-2 w-2 rounded-full bg-emerald-400" />
              {copiedBanner}
            </div>
          )}

          {/* Building Hero Strip */}
          <div className="rounded-2xl border border-slate-800/90 bg-gradient-to-br from-[#0F223B] to-[#0C1A2E] p-5 shadow-[0_12px_36px_rgba(0,0,0,0.28)]">
            <div className="flex flex-wrap items-start justify-between gap-4">
              <div>
                <div className="flex flex-wrap items-center gap-2">
                  <span className="rounded-md border border-emerald-500/30 bg-emerald-500/10 px-2 py-0.5 font-mono text-[11px] font-bold text-emerald-300">
                    RY {activeBuilding.reportingYear}
                  </span>
                  <span className="text-xs font-medium capitalize text-slate-400">
                    {activeBuilding.primaryType.replace(/_/g, ' ')} · {activeBuilding.address}, Los Angeles, CA{' '}
                    {activeBuilding.postalCode}
                  </span>
                </div>
                <h2 className="mt-1.5 text-2xl font-extrabold tracking-tight text-white">
                  {activeBuilding.buildingName}
                </h2>
              </div>

              <div className="flex items-center gap-3">
                <div className="rounded-xl border border-slate-700/80 bg-[#081322]/90 px-3 py-2 text-right">
                  <div className="font-mono text-[9px] font-bold uppercase tracking-wider text-slate-400">
                    LADBS 12-Digit ID
                  </div>
                  <div className="mt-0.5 flex items-center gap-2">
                    <span className="font-mono text-sm font-bold text-emerald-300 tabular-nums">
                      {activeBuilding.normalizedBuildingID}
                    </span>
                    <button
                      onClick={() =>
                        handleCopy(
                          'building-id',
                          `LADBS ID ${activeBuilding.normalizedBuildingID}`,
                          activeBuilding.normalizedBuildingID
                        )
                      }
                      className="rounded bg-slate-800 px-2 py-0.5 text-[10px] font-bold text-slate-200 transition hover:bg-emerald-500/20 hover:text-emerald-300"
                    >
                      {copiedKey === 'building-id' ? 'Copied' : 'Copy'}
                    </button>
                  </div>
                </div>
                <ComplianceRing passed={activePassedRules} size={52} />
              </div>
            </div>

            <div className="mt-4 grid grid-cols-2 gap-3 sm:grid-cols-4">
              <div className="rounded-xl border border-slate-800/90 bg-[#081322]/75 px-3.5 py-2.5">
                <div className="font-mono text-[9.5px] font-bold uppercase tracking-wider text-slate-400">
                  CBC / ESPM Area
                </div>
                <div className="mt-1 font-mono text-sm font-bold text-white tabular-nums">
                  {activeBuilding.cbcGrossSqFt.toLocaleString()} / {activeBuilding.espmGrossSqFt.toLocaleString()}
                </div>
                <div className="text-[10.5px] text-slate-400">sq ft</div>
              </div>

              <div className="rounded-xl border border-slate-800/90 bg-[#081322]/75 px-3.5 py-2.5">
                <div className="font-mono text-[9.5px] font-bold uppercase tracking-wider text-slate-400">
                  Meters Scanned
                </div>
                <div className="mt-1 font-mono text-sm font-bold text-emerald-300 tabular-nums">
                  {activeBuilding.meterScans.length}
                </div>
                <div className="text-[10.5px] text-slate-400">On-device OCR</div>
              </div>

              <div className="rounded-xl border border-slate-800/90 bg-[#081322]/75 px-3.5 py-2.5">
                <div className="font-mono text-[9.5px] font-bold uppercase tracking-wider text-slate-400">
                  Utility Periods
                </div>
                <div className="mt-1 font-mono text-sm font-bold text-blue-300 tabular-nums">
                  {activeBuilding.billEntries.length}
                </div>
                <div className="text-[10.5px] text-slate-400">Parsed rows</div>
              </div>

              <div className="rounded-xl border border-slate-800/90 bg-[#081322]/75 px-3.5 py-2.5">
                <div className="font-mono text-[9.5px] font-bold uppercase tracking-wider text-slate-400">
                  3-Gate Status
                </div>
                <div className="mt-1 font-mono text-sm font-bold text-amber-300 tabular-nums">
                  {gatesCompleted} / 3
                </div>
                <div className="text-[10.5px] text-slate-400">Due June 1</div>
              </div>
            </div>
          </div>

          {/* 1. Chrome Hybrid AI Executive Brief */}
          <div className="rounded-2xl border border-slate-800/90 bg-[#0C192C]/90 p-5">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <div className="flex items-center gap-2">
                  <span className="font-mono text-[10px] font-bold uppercase tracking-widest text-emerald-400">
                    PREFER_ON_DEVICE
                  </span>
                  <span className="text-slate-600">·</span>
                  <span className="font-mono text-[10px] text-slate-400">
                    Chrome Gemini Nano 4 -&gt; {fb?.cloudModelName ?? 'gemini-4-neon'}
                  </span>
                </div>
                <h3 className="mt-1 text-base font-bold text-white">
                  Chrome Hybrid AI Executive Compliance Brief
                </h3>
              </div>
              <button
                onClick={handleGenerateBrief}
                disabled={briefLoading}
                className="inline-flex items-center gap-2 rounded-xl bg-emerald-500 px-4 py-2 text-xs font-bold text-[#071322] shadow-[0_4px_16px_rgba(20,184,138,0.28)] transition hover:bg-emerald-400 disabled:opacity-50"
              >
                {briefLoading ? 'Generating Brief...' : 'Generate Executive Brief'}
              </button>
            </div>

            {brief && (
              <div className="mt-4 space-y-3 rounded-xl border border-slate-800 bg-[#081322] p-4">
                <div className="flex flex-wrap items-center justify-between gap-2 border-b border-slate-800/80 pb-2.5">
                  <span
                    className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 font-mono text-[11px] font-bold ${
                      brief.inferenceSource === 'ON_DEVICE'
                        ? 'bg-emerald-500/15 text-emerald-300'
                        : brief.inferenceSource === 'IN_CLOUD'
                          ? 'bg-blue-500/15 text-blue-300'
                          : 'bg-amber-500/15 text-amber-300'
                    }`}
                  >
                    {brief.inferenceSource} · {brief.modelLabel} · {brief.latencyMs}ms
                  </span>
                  <button
                    onClick={() => handleCopy('brief', 'Executive Brief', brief.text)}
                    className="rounded-md border border-slate-700 px-2.5 py-1 text-[11px] font-semibold text-slate-300 hover:bg-slate-800"
                  >
                    {copiedKey === 'brief' ? 'Copied' : 'Copy Brief'}
                  </button>
                </div>

                <ul className="space-y-2 text-sm leading-relaxed text-slate-200">
                  {formatBriefLines(brief.text).map((line, idx) => (
                    <li key={idx} className="flex items-start gap-2.5">
                      <span className="mt-2 h-1.5 w-1.5 shrink-0 rounded-full bg-emerald-400" />
                      <span>{line.replace(/^[•\-*]\s*/, '')}</span>
                    </li>
                  ))}
                </ul>

                {brief.note && (
                  <p className="rounded-lg bg-slate-900/90 px-3 py-2 text-xs text-slate-400">
                    {brief.note}
                  </p>
                )}
              </div>
            )}
          </div>

          {/* 2. Walkthrough Cross-Check Findings */}
          <div className="rounded-2xl border border-slate-800/90 bg-[#0C192C]/90 p-5">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div>
                <span className="font-mono text-[10px] font-bold uppercase tracking-widest text-blue-400">
                  ONLY_IN_CLOUD · MULTIMODAL AUDIT
                </span>
                <h3 className="mt-0.5 text-base font-bold text-white">
                  {fb?.cloudModelName ?? 'gemini-4-neon'} Walkthrough Cross-Check Findings
                </h3>
              </div>

              {activeBuilding.crossCheckAudit && (
                <div className="flex flex-wrap gap-1.5 font-mono text-[10.5px]">
                  <span className="rounded-full bg-blue-500/15 px-2.5 py-1 font-semibold text-blue-300">
                    {activeBuilding.crossCheckAudit.snapshotsReviewedCount} Snapshots
                  </span>
                  <span className="rounded-full bg-blue-500/15 px-2.5 py-1 font-semibold text-blue-300">
                    {activeBuilding.crossCheckAudit.videoReviewed ? '1 Video' : '0 Videos'}
                  </span>
                  <span className="rounded-full bg-violet-500/15 px-2.5 py-1 font-semibold text-violet-300">
                    {activeBuilding.crossCheckAudit.tenantDocsKeptOnDeviceCount} Local PII
                  </span>
                </div>
              )}
            </div>

            {activeBuilding.crossCheckAudit ? (
              <div className="mt-3.5 space-y-3">
                <p className="text-xs leading-relaxed text-slate-300">
                  {activeBuilding.crossCheckAudit.overallSummary}
                </p>

                <div className="space-y-2.5">
                  {activeBuilding.crossCheckAudit.findings.map((f) => {
                    const accent =
                      f.category === 'verified'
                        ? {
                            border: 'border-l-emerald-400',
                            pill: 'bg-emerald-500/15 text-emerald-300',
                          }
                        : f.category === 'upgraded'
                          ? {
                              border: 'border-l-blue-400',
                              pill: 'bg-blue-500/15 text-blue-300',
                            }
                          : {
                              border: 'border-l-amber-400',
                              pill: 'bg-amber-500/20 text-amber-300',
                            };

                    return (
                      <div
                        key={f.id}
                        className={`rounded-xl border border-slate-800 border-l-4 ${accent.border} bg-[#081322] p-3.5`}
                      >
                        <div className="flex flex-wrap items-center justify-between gap-2">
                          <div className="flex items-center gap-2">
                            <span
                              className={`rounded-full px-2.5 py-0.5 font-mono text-[10px] font-bold uppercase ${accent.pill}`}
                            >
                              {f.category.replace(/_/g, ' ')}
                            </span>
                            {f.applied && (
                              <span className="rounded-full bg-emerald-500/10 px-2 py-0.5 text-[10px] font-semibold text-emerald-300">
                                Applied on iOS
                              </span>
                            )}
                          </div>
                          {f.videoTimestamp && (
                            <span className="rounded-md bg-slate-800/90 px-2 py-0.5 font-mono text-[11px] font-bold text-slate-200">
                              @ {f.videoTimestamp}
                            </span>
                          )}
                        </div>
                        <h4 className="mt-2 text-sm font-bold text-white">{f.title}</h4>
                        <p className="mt-0.5 text-xs leading-relaxed text-slate-400">{f.detail}</p>
                      </div>
                    );
                  })}
                </div>
              </div>
            ) : (
              <p className="mt-2 text-xs text-slate-400">
                No walkthrough cross-check uploaded yet from iOS.
              </p>
            )}
          </div>

          {/* 3. Sovereign Tenant Privacy Receipts */}
          <div className="rounded-2xl border border-violet-500/30 bg-[#0C192C]/90 p-5">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div>
                <span className="font-mono text-[10px] font-bold uppercase tracking-widest text-violet-400">
                  ONLY_ON_DEVICE · HARDWARE PRIVACY BOUNDARY
                </span>
                <h3 className="mt-0.5 text-base font-bold text-white">
                  Append-Only Tenant Privacy Receipts
                </h3>
              </div>
              <span className="rounded-full border border-violet-500/40 bg-violet-500/15 px-3 py-1 font-mono text-[11px] font-bold text-violet-200">
                0B Raw PII Sent to Cloud
              </span>
            </div>

            <div className="mt-3.5 space-y-3">
              {buildingReceipts.length === 0 ? (
                <p className="text-xs text-slate-400">No tenant PII receipts recorded yet.</p>
              ) : (
                buildingReceipts.map((r) => (
                  <div
                    key={r.id}
                    className="rounded-xl border border-violet-500/25 bg-[#121633]/70 p-4"
                  >
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <span className="text-sm font-bold text-violet-100">{r.documentLabel}</span>
                      <span className="rounded-full bg-violet-500/20 px-2.5 py-0.5 font-mono text-[11px] font-bold text-violet-200">
                        {r.bytesSentToCloud}B Raw PII to Cloud
                      </span>
                    </div>
                    <p className="mt-1.5 text-xs leading-relaxed text-slate-300">
                      {r.redactedSummary}
                    </p>

                    <div className="mt-3 grid grid-cols-4 gap-2">
                      {[
                        { label: 'Names', value: r.scrubbedNamesCount },
                        { label: 'Phones', value: r.scrubbedPhonesCount },
                        { label: 'Emails', value: r.scrubbedEmailsCount },
                        { label: 'Accounts', value: r.scrubbedAccountDigitsCount },
                      ].map((stat) => (
                        <div
                          key={stat.label}
                          className="rounded-lg border border-violet-500/20 bg-[#081322]/75 px-2.5 py-1.5 text-center"
                        >
                          <div className="font-mono text-sm font-bold text-violet-300 tabular-nums">
                            {stat.value}
                          </div>
                          <div className="text-[10px] font-medium text-slate-400">{stat.label}</div>
                        </div>
                      ))}
                    </div>
                  </div>
                ))
              )}
            </div>
          </div>

          {/* 4. Desktop ESPM Filing Desk & 3-Gate Launchpad */}
          <div className="rounded-2xl border border-slate-800/90 bg-[#0C192C]/90 p-5">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <span className="font-mono text-[10px] font-bold uppercase tracking-widest text-emerald-400">
                  EPA PORTFOLIO MANAGER + LADBS
                </span>
                <h3 className="mt-0.5 text-base font-bold text-white">
                  Desktop ESPM Filing Desk
                </h3>
              </div>
              <button
                onClick={() =>
                  downloadCSV(
                    `ESPM_Property_${activeBuilding.normalizedBuildingID}.csv`,
                    buildPropertyCSV(activeBuilding)
                  )
                }
                className="rounded-xl border border-slate-700 bg-[#081322] px-3.5 py-2 text-xs font-bold text-slate-100 transition hover:border-emerald-500/40 hover:text-emerald-300"
              >
                Download Property CSV
              </button>
            </div>

            <div className="mt-4 space-y-2.5">
              {meterTSVs.length === 0 ? (
                <p className="text-xs text-slate-400">
                  No parsed meters synced yet. Import a utility bill PDF in Step 3 on iOS.
                </p>
              ) : (
                meterTSVs.map((m) => {
                  const summary = meterSummaries.get(m.title);
                  return (
                    <div
                      key={m.title}
                      className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-800 bg-[#081322] px-4 py-3"
                    >
                      <div>
                        <div className="flex flex-wrap items-center gap-2">
                          <span className="font-mono text-xs font-bold text-white">{m.title}</span>
                          {summary && summary.multiplier > 1 && (
                            <span className="rounded bg-blue-500/15 px-1.5 py-0.5 font-mono text-[10px] font-bold text-blue-300">
                              {summary.multiplier}x CT
                            </span>
                          )}
                        </div>
                        <div className="mt-0.5 text-[11px] text-slate-400 tabular-nums">
                          {m.rowCount} billing period(s)
                          {summary
                            ? ` · ${Math.round(summary.totalUsage).toLocaleString()} ${summary.unit} total`
                            : ''}
                        </div>
                      </div>
                      <button
                        onClick={() => handleCopy(`tsv-${m.title}`, m.title, m.tsv)}
                        className={`rounded-lg px-3.5 py-1.5 text-xs font-bold transition ${
                          copiedKey === `tsv-${m.title}`
                            ? 'bg-emerald-500/20 text-emerald-300'
                            : 'bg-emerald-500 text-[#071322] hover:bg-emerald-400'
                        }`}
                      >
                        {copiedKey === `tsv-${m.title}` ? 'Copied TSV' : 'Copy TSV'}
                      </button>
                    </div>
                  );
                })
              )}
            </div>

            {/* 3-Gate Filing Launchpad */}
            <div className="mt-5 grid gap-3 sm:grid-cols-3">
              <a
                href="https://ladbsservices2.lacity.org/EBEWE"
                target="_blank"
                rel="noreferrer"
                className="group rounded-xl border border-slate-800 bg-[#081322] p-3.5 transition hover:border-emerald-500/40"
              >
                <div className="flex items-center justify-between">
                  <span className="font-mono text-[10px] font-bold text-slate-400">GATE 1</span>
                  <span
                    className={`h-2 w-2 rounded-full ${
                      activeBuilding.checklist.ladbsRegistrationFeePaid
                        ? 'bg-emerald-400'
                        : 'bg-amber-400'
                    }`}
                  />
                </div>
                <div className="mt-1.5 text-xs font-bold text-white group-hover:text-emerald-300">
                  LADBS EBEWE Portal
                </div>
                <div className="mt-0.5 text-[11px] text-slate-400">$64.66 Fee · Due June 1</div>
              </a>

              <a
                href="https://portfoliomanager.energystar.gov/"
                target="_blank"
                rel="noreferrer"
                className="group rounded-xl border border-slate-800 bg-[#081322] p-3.5 transition hover:border-emerald-500/40"
              >
                <div className="flex items-center justify-between">
                  <span className="font-mono text-[10px] font-bold text-slate-400">GATE 2</span>
                  <span
                    className={`h-2 w-2 rounded-full ${
                      activeBuilding.checklist.espmWholeBuildingMetersAssociated &&
                      activeBuilding.checklist.espmDataQualityCheckerPassed
                        ? 'bg-emerald-400'
                        : 'bg-amber-400'
                    }`}
                  />
                </div>
                <div className="mt-1.5 text-xs font-bold text-white group-hover:text-emerald-300">
                  EPA Portfolio Manager
                </div>
                <div className="mt-0.5 text-[11px] text-slate-400">Paste TSV + Run 12/31 DQC</div>
              </a>

              <a
                href={`https://dbs.lacity.gov/benchmarking${activeBuilding.reportingYear}`}
                target="_blank"
                rel="noreferrer"
                className="group rounded-xl border border-slate-800 bg-[#081322] p-3.5 transition hover:border-emerald-500/40"
              >
                <div className="flex items-center justify-between">
                  <span className="font-mono text-[10px] font-bold text-slate-400">GATE 3</span>
                  <span
                    className={`h-2 w-2 rounded-full ${
                      activeBuilding.checklist.ladbsDataRequestTransmitted
                        ? 'bg-emerald-400'
                        : 'bg-amber-400'
                    }`}
                  />
                </div>
                <div className="mt-1.5 text-xs font-bold text-white group-hover:text-emerald-300">
                  LADBS Data Request
                </div>
                <div className="mt-0.5 text-[11px] text-slate-400">
                  Transmit RY {activeBuilding.reportingYear} Report
                </div>
              </a>
            </div>
          </div>
        </section>
      </main>
    </div>
  );
}
