import { useEffect, useMemo, useState } from 'react';
import { collection, onSnapshot, query, where } from 'firebase/firestore';
import { IMMUTABLE_DEMO_BUILDING, IMMUTABLE_DEMO_RECEIPTS } from './data/demoBuilding';
import { initFirebaseContext, type FirebaseContext } from './services/firebase';
import { generateExecutiveBrief, type ExecutiveBriefResult } from './services/hybridAI';
import { buildMeterTSVs, buildPropertyCSV, downloadCSV } from './services/espmExport';
import type { EBEWEBuilding, PrivacyReceipt } from './types/ebewe';

function WattwalkLogo({ size = 38 }: { size?: number }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 64 64"
      fill="none"
      xmlns="http://www.w3.org/2000/svg"
      className="shrink-0 drop-shadow-[0_0_12px_rgba(200,255,46,0.28)]"
      aria-label="Wattwalk Logo"
    >
      <rect width="64" height="64" rx="16" fill="#090B0E" />
      <rect x="6" y="6" width="52" height="52" rx="11" stroke="#C8FF2E" strokeWidth="4.2" />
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

function ComplianceRing({ passed, total = 17, size = 50 }: { passed: number; total?: number; size?: number }) {
  const clamped = Math.max(0, Math.min(total, passed));
  const strokeWidth = 4.5;
  const radius = (size - strokeWidth) / 2;
  const circumference = 2 * Math.PI * radius;
  const progress = total > 0 ? clamped / total : 0;
  const dashOffset = circumference * (1 - progress);
  const strokeColor = clamped >= total ? '#C8FF2E' : progress >= 0.75 ? '#38BDF8' : '#FF7533';

  return (
    <div className="relative inline-flex shrink-0 items-center justify-center" style={{ width: size, height: size }}>
      <svg width={size} height={size} className="-rotate-90">
        <circle
          cx={size / 2}
          cy={size / 2}
          r={radius}
          fill="none"
          stroke="rgba(255, 255, 255, 0.08)"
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
          style={{ filter: `drop-shadow(0 0 6px ${strokeColor}80)` }}
          className="transition-all duration-500"
        />
      </svg>
      <div className="absolute inset-0 flex flex-col items-center justify-center leading-none">
        <span className="font-display text-xs font-bold text-white tabular-nums">{clamped}</span>
        <span className="font-mono text-[9px] text-zinc-400">/{total}</span>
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
    <div className="min-h-screen text-zinc-100">
      {/* Frosted Obsidian Instrument Header */}
      <header className="sticky top-0 z-30 border-b border-white/10 bg-[#06070A]/80 backdrop-blur-2xl">
        <div className="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-4 px-6 py-3.5">
          <div className="flex items-center gap-3.5">
            <WattwalkLogo size={38} />
            <div>
              <div className="flex items-center gap-2.5">
                <h1 className="font-display text-xl font-bold tracking-tight text-white">
                  Wattwalk
                </h1>
                <span className="rounded-full border border-[#C8FF2E]/35 bg-[#C8FF2E]/10 px-2.5 py-0.5 font-mono text-[10px] font-bold uppercase tracking-widest text-[#C8FF2E]">
                  LA EBEWE Filing Desk
                </span>
              </div>
              <p className="text-xs text-zinc-400">
                iOS Field Instrument + Chrome Gemini Nano 4 / Firebase AI Logic (
                <span className="font-mono text-sky-300">
                  {fb?.cloudModelName ?? 'gemini-4-neon'}
                </span>
                )
              </p>
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-2.5">
            <span
              className={`inline-flex items-center gap-2.5 rounded-full border px-3.5 py-1.5 font-mono text-[11px] font-bold ${
                fb?.configured
                  ? 'border-[#C8FF2E]/35 bg-[#C8FF2E]/10 text-[#C8FF2E]'
                  : 'border-[#FF7533]/35 bg-[#FF7533]/10 text-[#FF7533]'
              }`}
            >
              <span
                className={`ww-radar relative h-2 w-2 rounded-full ${
                  fb?.configured ? 'bg-[#C8FF2E] text-[#C8FF2E]' : 'bg-[#FF7533] text-[#FF7533]'
                }`}
              />
              {fb?.configured ? 'FIRESTORE LIVE' : 'LOCAL PREVIEW'}
            </span>

            <label className="flex items-center gap-2 rounded-full border border-white/10 bg-white/[0.04] px-3.5 py-1.5 text-xs">
              <span className="font-mono text-[10px] font-bold uppercase tracking-wider text-zinc-500">
                WS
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

      <main className="mx-auto grid max-w-7xl gap-6 px-6 py-7 lg:grid-cols-12">
        {/* Left Rail: Active Dossiers + Hybrid Routing Legend */}
        <aside className="space-y-4 lg:col-span-4">
          <div className="flex items-center justify-between">
            <h2 className="font-mono text-[10.5px] font-bold uppercase tracking-[0.16em] text-zinc-400">
              Active Dossiers ({buildings.length})
            </h2>
            <button
              onClick={() => {
                setBuildings([IMMUTABLE_DEMO_BUILDING]);
                setReceipts(IMMUTABLE_DEMO_RECEIPTS);
                setSelectedId(IMMUTABLE_DEMO_BUILDING.id);
                setBrief(null);
              }}
              className="rounded-full border border-white/12 bg-white/[0.04] px-3 py-1 font-mono text-[11px] font-semibold text-zinc-200 transition hover:border-[#C8FF2E]/50 hover:text-[#C8FF2E]"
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
                  className={`ww-card group w-full rounded-2xl p-4 text-left transition-all duration-200 hover:-translate-y-0.5 ${
                    isSelected
                      ? '!border-[#C8FF2E]/55 shadow-[0_0_28px_rgba(200,255,46,0.09)]'
                      : 'hover:!border-white/20'
                  }`}
                >
                  <div className="flex items-start justify-between gap-3">
                    <div className="min-w-0">
                      <div className="flex flex-wrap items-center gap-1.5">
                        <span className="rounded-md bg-white/[0.07] px-1.5 py-0.5 font-mono text-[10px] font-bold text-[#C8FF2E]">
                          {b.normalizedBuildingID}
                        </span>
                        <span className="rounded-md bg-sky-400/15 px-1.5 py-0.5 font-mono text-[10px] font-bold text-sky-300">
                          {b.updatedByPlatform === 'ios' ? 'iOS SYNC' : b.updatedByPlatform}
                        </span>
                      </div>
                      <div className="font-display mt-2 truncate text-base font-bold text-white">
                        {b.buildingName}
                      </div>
                      <div className="mt-0.5 truncate text-xs text-zinc-400">
                        {b.address}, LA {b.postalCode}
                      </div>
                    </div>
                    <ComplianceRing passed={passed} size={46} />
                  </div>

                  <div className="ww-perforated mt-3.5 flex flex-wrap items-center gap-2 pt-3 font-mono text-[10.5px] font-bold">
                    <span
                      className={`rounded-full px-2.5 py-0.5 ${
                        b.blockerCount === 0
                          ? 'bg-[#C8FF2E]/15 text-[#C8FF2E]'
                          : 'bg-rose-500/15 text-rose-400'
                      }`}
                    >
                      {b.blockerCount} BLOCKERS
                    </span>
                    <span className="rounded-full bg-[#FF7533]/15 px-2.5 py-0.5 text-[#FF7533]">
                      {b.warningCount} WARN
                    </span>
                    <span className="ml-auto text-zinc-400 tabular-nums">
                      {b.cbcGrossSqFt.toLocaleString()} SF
                    </span>
                  </div>
                </button>
              );
            })}
          </div>

          {/* 3-Tier Hybrid AI Routing Architecture */}
          <div className="ww-card rounded-2xl p-4">
            <h3 className="font-mono text-[10px] font-bold uppercase tracking-[0.16em] text-zinc-400">
              Hybrid AI Routing Matrix
            </h3>
            <div className="mt-3.5 space-y-3 text-xs">
              <div className="flex items-start gap-2.5">
                <span className="mt-1 h-2 w-2 shrink-0 rounded-full bg-[#C8FF2E] shadow-[0_0_8px_#C8FF2E]" />
                <div>
                  <div className="font-mono text-[11px] font-bold text-[#C8FF2E]">
                    PREFER_ON_DEVICE · $0
                  </div>
                  <p className="mt-0.5 text-[11.5px] text-zinc-400">
                    Apple Foundation Models on iOS & Chrome Gemini Nano 4 on desktop.
                  </p>
                </div>
              </div>
              <div className="flex items-start gap-2.5">
                <span className="mt-1 h-2 w-2 shrink-0 rounded-full bg-purple-400 shadow-[0_0_8px_#c084fc]" />
                <div>
                  <div className="font-mono text-[11px] font-bold text-purple-300">
                    ONLY_ON_DEVICE · 0B CLOUD
                  </div>
                  <p className="mt-0.5 text-[11.5px] text-zinc-400">
                    Tenant lease & CISR PII scrubbing locked strictly in local hardware.
                  </p>
                </div>
              </div>
              <div className="flex items-start gap-2.5">
                <span className="mt-1 h-2 w-2 shrink-0 rounded-full bg-sky-400 shadow-[0_0_8px_#38bdf8]" />
                <div>
                  <div className="font-mono text-[11px] font-bold text-sky-300">
                    ONLY_IN_CLOUD · {fb?.cloudModelName ?? 'gemini-4-neon'}
                  </div>
                  <p className="mt-0.5 text-[11.5px] text-zinc-400">
                    Walkthrough video cross-check, 6-page PDF parsing, and DQC templates.
                  </p>
                </div>
              </div>
            </div>
          </div>
        </aside>

        {/* Right Command Desk */}
        <section className="space-y-5 lg:col-span-8">
          {copiedBanner && (
            <div className="ww-fade-up flex items-center gap-2.5 rounded-2xl border border-[#C8FF2E]/45 bg-[#C8FF2E]/12 px-4 py-3 font-mono text-xs font-bold text-[#C8FF2E] shadow-lg backdrop-blur-xl">
              <span className="h-2 w-2 rounded-full bg-[#C8FF2E]" />
              {copiedBanner}
            </div>
          )}

          {/* Flighty-Style Building Dossier Hero */}
          <div className="ww-card ww-fade-up relative overflow-hidden rounded-3xl p-6">
            <div className="pointer-events-none absolute -top-24 -right-24 h-64 w-64 rounded-full bg-[#C8FF2E]/10 blur-3xl" />

            <div className="relative flex flex-wrap items-start justify-between gap-4">
              <div>
                <div className="flex flex-wrap items-center gap-2">
                  <span className="rounded-md bg-[#C8FF2E]/15 px-2 py-0.5 font-mono text-[10.5px] font-bold text-[#C8FF2E]">
                    RY {activeBuilding.reportingYear}
                  </span>
                  <span className="font-mono text-[11px] uppercase tracking-wider text-zinc-400">
                    {activeBuilding.primaryType.replace(/_/g, ' ')} · {activeBuilding.address}, LA{' '}
                    {activeBuilding.postalCode}
                  </span>
                </div>
                <h2 className="font-display mt-2 text-3xl font-bold tracking-tight text-white">
                  {activeBuilding.buildingName}
                </h2>
              </div>

              <div className="flex items-center gap-3.5">
                <div className="rounded-2xl border border-white/10 bg-black/45 px-3.5 py-2.5 text-right backdrop-blur-md">
                  <div className="font-mono text-[9px] font-bold uppercase tracking-widest text-zinc-400">
                    LADBS 12-Digit ID
                  </div>
                  <div className="mt-1 flex items-center gap-2">
                    <span className="font-mono text-sm font-bold text-[#C8FF2E] tabular-nums">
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
                      className="rounded-full bg-[#C8FF2E] px-2.5 py-0.5 font-mono text-[10px] font-bold text-[#06070A] transition hover:brightness-110"
                    >
                      {copiedKey === 'building-id' ? 'COPIED' : 'COPY'}
                    </button>
                  </div>
                </div>
                <ComplianceRing passed={activePassedRules} size={56} />
              </div>
            </div>

            <div className="ww-perforated relative mt-5 grid grid-cols-2 gap-3 pt-5 sm:grid-cols-4">
              <div className="rounded-2xl border border-white/[0.07] bg-white/[0.025] px-3.5 py-3">
                <div className="font-mono text-[9.5px] font-bold uppercase tracking-wider text-zinc-400">
                  CBC / ESPM
                </div>
                <div className="font-display mt-1 text-base font-bold text-white tabular-nums">
                  {activeBuilding.cbcGrossSqFt.toLocaleString()}
                </div>
                <div className="font-mono text-[10px] text-zinc-500">
                  ESPM {activeBuilding.espmGrossSqFt.toLocaleString()} sf
                </div>
              </div>

              <div className="rounded-2xl border border-white/[0.07] bg-white/[0.025] px-3.5 py-3">
                <div className="font-mono text-[9.5px] font-bold uppercase tracking-wider text-zinc-400">
                  Meters Scanned
                </div>
                <div className="font-display mt-1 text-base font-bold text-[#C8FF2E] tabular-nums">
                  {activeBuilding.meterScans.length}
                </div>
                <div className="font-mono text-[10px] text-zinc-500">Apple FM ($0)</div>
              </div>

              <div className="rounded-2xl border border-white/[0.07] bg-white/[0.025] px-3.5 py-3">
                <div className="font-mono text-[9.5px] font-bold uppercase tracking-wider text-zinc-400">
                  Bill Periods
                </div>
                <div className="font-display mt-1 text-base font-bold text-sky-400 tabular-nums">
                  {activeBuilding.billEntries.length}
                </div>
                <div className="font-mono text-[10px] text-zinc-500">Multi-page PDF</div>
              </div>

              <div className="rounded-2xl border border-white/[0.07] bg-white/[0.025] px-3.5 py-3">
                <div className="font-mono text-[9.5px] font-bold uppercase tracking-wider text-zinc-400">
                  3-Gate Filing
                </div>
                <div className="font-display mt-1 text-base font-bold text-[#FF7533] tabular-nums">
                  {gatesCompleted} / 3
                </div>
                <div className="font-mono text-[10px] text-zinc-500">Due June 1</div>
              </div>
            </div>
          </div>

          {/* 1. Chrome Hybrid AI Executive Brief */}
          <div className="ww-card ww-fade-up rounded-3xl p-6">
            <div className="flex flex-wrap items-center justify-between gap-4">
              <div>
                <div className="flex items-center gap-2 font-mono text-[10px] font-bold uppercase tracking-widest">
                  <span className="text-[#C8FF2E]">PREFER_ON_DEVICE</span>
                  <span className="text-zinc-600">/</span>
                  <span className="text-zinc-400">
                    Chrome Gemini Nano 4 -&gt; {fb?.cloudModelName ?? 'gemini-4-neon'}
                  </span>
                </div>
                <h3 className="font-display mt-1 text-lg font-bold text-white">
                  Chrome Hybrid AI Executive Compliance Brief
                </h3>
              </div>
              <button
                onClick={handleGenerateBrief}
                disabled={briefLoading}
                className="inline-flex items-center gap-2 rounded-full bg-[#C8FF2E] px-5 py-2.5 text-xs font-extrabold text-[#06070A] shadow-[0_0_24px_rgba(200,255,46,0.28)] transition hover:scale-[1.02] hover:brightness-105 active:scale-[0.98] disabled:opacity-50"
              >
                {briefLoading ? 'Synthesizing Brief...' : 'Generate Executive Brief'}
              </button>
            </div>

            {brief && (
              <div className="mt-5 space-y-3.5 rounded-2xl border border-white/10 bg-black/50 p-4">
                <div className="flex flex-wrap items-center justify-between gap-2 border-b border-white/10 pb-3">
                  <span
                    className={`inline-flex items-center gap-1.5 rounded-full px-3 py-1 font-mono text-[11px] font-bold ${
                      brief.inferenceSource === 'ON_DEVICE'
                        ? 'bg-[#C8FF2E]/15 text-[#C8FF2E]'
                        : brief.inferenceSource === 'IN_CLOUD'
                          ? 'bg-sky-400/15 text-sky-300'
                          : 'bg-[#FF7533]/15 text-[#FF7533]'
                    }`}
                  >
                    {brief.inferenceSource} · {brief.modelLabel} · {brief.latencyMs}ms
                  </span>
                  <button
                    onClick={() => handleCopy('brief', 'Executive Brief', brief.text)}
                    className="rounded-full border border-white/12 px-3 py-1 font-mono text-[10.5px] font-bold text-zinc-300 transition hover:border-[#C8FF2E]/40 hover:text-[#C8FF2E]"
                  >
                    {copiedKey === 'brief' ? 'COPIED' : 'COPY'}
                  </button>
                </div>

                <ul className="space-y-2.5 text-sm leading-relaxed text-zinc-200">
                  {formatBriefLines(brief.text).map((line, idx) => (
                    <li key={idx} className="flex items-start gap-3">
                      <span className="mt-2 h-1.5 w-1.5 shrink-0 rounded-full bg-[#C8FF2E]" />
                      <span>{line.replace(/^[•\-*]\s*/, '')}</span>
                    </li>
                  ))}
                </ul>

                {brief.note && (
                  <p className="rounded-xl border border-white/[0.06] bg-white/[0.03] px-3.5 py-2.5 text-xs text-zinc-400">
                    {brief.note}
                  </p>
                )}
              </div>
            )}
          </div>

          {/* 2. Multimodal Video Walkthrough Cross-Check */}
          <div className="ww-card ww-fade-up rounded-3xl p-6">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <span className="font-mono text-[10px] font-bold uppercase tracking-widest text-sky-400">
                  ONLY_IN_CLOUD / MULTIMODAL VIDEO AUDIT
                </span>
                <h3 className="font-display mt-1 text-lg font-bold text-white">
                  {fb?.cloudModelName ?? 'gemini-4-neon'} Walkthrough Cross-Check Findings
                </h3>
              </div>

              {activeBuilding.crossCheckAudit && (
                <div className="flex flex-wrap gap-1.5 font-mono text-[10.5px] font-bold">
                  <span className="rounded-full bg-sky-400/15 px-2.5 py-1 text-sky-300">
                    {activeBuilding.crossCheckAudit.snapshotsReviewedCount} SNAPSHOTS
                  </span>
                  <span className="rounded-full bg-sky-400/15 px-2.5 py-1 text-sky-300">
                    {activeBuilding.crossCheckAudit.videoReviewed ? '1 VIDEO' : '0 VIDEOS'}
                  </span>
                  <span className="rounded-full bg-purple-500/15 px-2.5 py-1 text-purple-300">
                    {activeBuilding.crossCheckAudit.tenantDocsKeptOnDeviceCount} LOCAL PII
                  </span>
                </div>
              )}
            </div>

            {activeBuilding.crossCheckAudit ? (
              <div className="mt-4 space-y-3.5">
                <p className="text-xs leading-relaxed text-zinc-300">
                  {activeBuilding.crossCheckAudit.overallSummary}
                </p>

                <div className="space-y-2.5">
                  {activeBuilding.crossCheckAudit.findings.map((f) => {
                    const style =
                      f.category === 'verified'
                        ? {
                            border: 'border-l-[#C8FF2E]',
                            pill: 'bg-[#C8FF2E]/15 text-[#C8FF2E]',
                          }
                        : f.category === 'upgraded'
                          ? {
                              border: 'border-l-sky-400',
                              pill: 'bg-sky-400/15 text-sky-300',
                            }
                          : {
                              border: 'border-l-[#FF7533]',
                              pill: 'bg-[#FF7533]/18 text-[#FF7533]',
                            };

                    return (
                      <div
                        key={f.id}
                        className={`rounded-2xl border border-white/[0.08] border-l-4 ${style.border} bg-black/45 p-4`}
                      >
                        <div className="flex flex-wrap items-center justify-between gap-2">
                          <div className="flex items-center gap-2">
                            <span
                              className={`rounded-full px-2.5 py-0.5 font-mono text-[10px] font-bold uppercase ${style.pill}`}
                            >
                              {f.category.replace(/_/g, ' ')}
                            </span>
                            {f.applied && (
                              <span className="rounded-full bg-[#C8FF2E]/12 px-2.5 py-0.5 font-mono text-[10px] font-bold text-[#C8FF2E]">
                                APPLIED ON iOS
                              </span>
                            )}
                          </div>
                          {f.videoTimestamp && (
                            <span className="rounded-md border border-white/10 bg-white/[0.06] px-2 py-0.5 font-mono text-[11px] font-bold text-white">
                              @ {f.videoTimestamp}
                            </span>
                          )}
                        </div>
                        <h4 className="font-display mt-2 text-sm font-bold text-white">
                          {f.title}
                        </h4>
                        <p className="mt-1 text-xs leading-relaxed text-zinc-400">{f.detail}</p>
                      </div>
                    );
                  })}
                </div>
              </div>
            ) : (
              <p className="mt-3 text-xs text-zinc-400">
                No walkthrough cross-check uploaded yet from iOS.
              </p>
            )}
          </div>

          {/* 3. Sovereign Hardware Privacy Audit Ledger */}
          <div className="ww-card ww-fade-up !border-purple-500/35 rounded-3xl p-6">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div>
                <span className="font-mono text-[10px] font-bold uppercase tracking-widest text-purple-400">
                  ONLY_ON_DEVICE / CRYPTOGRAPHIC PRIVACY LEDGER
                </span>
                <h3 className="font-display mt-1 text-lg font-bold text-white">
                  Append-Only Tenant Privacy Receipts
                </h3>
              </div>
              <span className="rounded-full border border-purple-400/40 bg-purple-500/15 px-3 py-1 font-mono text-[11px] font-bold text-purple-200">
                0B RAW PII TO CLOUD
              </span>
            </div>

            <div className="mt-4 space-y-3">
              {buildingReceipts.length === 0 ? (
                <p className="text-xs text-zinc-400">No tenant PII receipts recorded yet.</p>
              ) : (
                buildingReceipts.map((r) => (
                  <div
                    key={r.id}
                    className="rounded-2xl border border-purple-400/25 bg-purple-950/20 p-4"
                  >
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <span className="font-display text-sm font-bold text-purple-100">
                        {r.documentLabel}
                      </span>
                      <span className="rounded-full bg-purple-500/25 px-2.5 py-0.5 font-mono text-[11px] font-bold text-purple-200">
                        {r.bytesSentToCloud}B RAW PII
                      </span>
                    </div>
                    <p className="mt-2 text-xs leading-relaxed text-zinc-300">
                      {r.redactedSummary}
                    </p>

                    <div className="mt-3.5 grid grid-cols-4 gap-2">
                      {[
                        { label: 'NAMES', value: r.scrubbedNamesCount },
                        { label: 'PHONES', value: r.scrubbedPhonesCount },
                        { label: 'EMAILS', value: r.scrubbedEmailsCount },
                        { label: 'ACCTS', value: r.scrubbedAccountDigitsCount },
                      ].map((stat) => (
                        <div
                          key={stat.label}
                          className="rounded-xl border border-purple-400/20 bg-black/50 px-2.5 py-2 text-center"
                        >
                          <div className="font-display text-base font-bold text-purple-300 tabular-nums">
                            {stat.value}
                          </div>
                          <div className="font-mono text-[9.5px] font-bold text-zinc-400">
                            {stat.label}
                          </div>
                        </div>
                      ))}
                    </div>
                  </div>
                ))
              )}
            </div>
          </div>

          {/* 4. Desktop ESPM Filing Desk & 3-Gate Launchpad */}
          <div className="ww-card ww-fade-up rounded-3xl p-6">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <span className="font-mono text-[10px] font-bold uppercase tracking-widest text-[#C8FF2E]">
                  EPA PORTFOLIO MANAGER + LADBS
                </span>
                <h3 className="font-display mt-1 text-lg font-bold text-white">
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
                className="rounded-full border border-white/15 bg-white/[0.04] px-4 py-2 font-mono text-[11px] font-bold text-white transition hover:border-[#C8FF2E]/50 hover:text-[#C8FF2E]"
              >
                DOWNLOAD CSV
              </button>
            </div>

            <div className="mt-4 space-y-2.5">
              {meterTSVs.length === 0 ? (
                <p className="text-xs text-zinc-400">
                  No parsed meters synced yet. Import a utility bill PDF in Step 3 on iOS.
                </p>
              ) : (
                meterTSVs.map((m) => {
                  const summary = meterSummaries.get(m.title);
                  return (
                    <div
                      key={m.title}
                      className="flex flex-wrap items-center justify-between gap-3 rounded-2xl border border-white/[0.08] bg-black/45 px-4 py-3.5"
                    >
                      <div>
                        <div className="flex flex-wrap items-center gap-2">
                          <span className="font-mono text-xs font-bold text-white">{m.title}</span>
                          {summary && summary.multiplier > 1 && (
                            <span className="rounded-md bg-sky-400/15 px-1.5 py-0.5 font-mono text-[10px] font-bold text-sky-300">
                              {summary.multiplier}x CT
                            </span>
                          )}
                        </div>
                        <div className="mt-1 font-mono text-[11px] text-zinc-400 tabular-nums">
                          {m.rowCount} period(s)
                          {summary
                            ? ` · ${Math.round(summary.totalUsage).toLocaleString()} ${summary.unit} total`
                            : ''}
                        </div>
                      </div>
                      <button
                        onClick={() => handleCopy(`tsv-${m.title}`, m.title, m.tsv)}
                        className={`rounded-full px-4 py-1.5 font-mono text-[11px] font-bold transition ${
                          copiedKey === `tsv-${m.title}`
                            ? 'bg-[#C8FF2E]/20 text-[#C8FF2E]'
                            : 'bg-[#C8FF2E] text-[#06070A] hover:brightness-110'
                        }`}
                      >
                        {copiedKey === `tsv-${m.title}` ? 'COPIED TSV' : 'COPY TSV'}
                      </button>
                    </div>
                  );
                })
              )}
            </div>

            {/* 3-Gate Filing Launchpad */}
            <div className="ww-perforated mt-5 grid gap-3 pt-5 sm:grid-cols-3">
              <a
                href="https://ladbsservices2.lacity.org/EBEWE"
                target="_blank"
                rel="noreferrer"
                className="group rounded-2xl border border-white/[0.08] bg-black/45 p-4 transition hover:-translate-y-0.5 hover:border-[#C8FF2E]/45"
              >
                <div className="flex items-center justify-between">
                  <span className="font-mono text-[10px] font-bold text-zinc-400">GATE 01</span>
                  <span
                    className={`h-2 w-2 rounded-full ${
                      activeBuilding.checklist.ladbsRegistrationFeePaid
                        ? 'bg-[#C8FF2E] shadow-[0_0_8px_#C8FF2E]'
                        : 'bg-[#FF7533]'
                    }`}
                  />
                </div>
                <div className="font-display mt-2 text-sm font-bold text-white group-hover:text-[#C8FF2E]">
                  LADBS EBEWE Portal
                </div>
                <div className="mt-0.5 font-mono text-[10.5px] text-zinc-400">
                  $64.66 Fee · Due June 1
                </div>
              </a>

              <a
                href="https://portfoliomanager.energystar.gov/"
                target="_blank"
                rel="noreferrer"
                className="group rounded-2xl border border-white/[0.08] bg-black/45 p-4 transition hover:-translate-y-0.5 hover:border-[#C8FF2E]/45"
              >
                <div className="flex items-center justify-between">
                  <span className="font-mono text-[10px] font-bold text-zinc-400">GATE 02</span>
                  <span
                    className={`h-2 w-2 rounded-full ${
                      activeBuilding.checklist.espmWholeBuildingMetersAssociated &&
                      activeBuilding.checklist.espmDataQualityCheckerPassed
                        ? 'bg-[#C8FF2E] shadow-[0_0_8px_#C8FF2E]'
                        : 'bg-[#FF7533]'
                    }`}
                  />
                </div>
                <div className="font-display mt-2 text-sm font-bold text-white group-hover:text-[#C8FF2E]">
                  EPA Portfolio Manager
                </div>
                <div className="mt-0.5 font-mono text-[10.5px] text-zinc-400">
                  Paste TSV + 12/31 DQC
                </div>
              </a>

              <a
                href={`https://dbs.lacity.gov/benchmarking${activeBuilding.reportingYear}`}
                target="_blank"
                rel="noreferrer"
                className="group rounded-2xl border border-white/[0.08] bg-black/45 p-4 transition hover:-translate-y-0.5 hover:border-[#C8FF2E]/45"
              >
                <div className="flex items-center justify-between">
                  <span className="font-mono text-[10px] font-bold text-zinc-400">GATE 03</span>
                  <span
                    className={`h-2 w-2 rounded-full ${
                      activeBuilding.checklist.ladbsDataRequestTransmitted
                        ? 'bg-[#C8FF2E] shadow-[0_0_8px_#C8FF2E]'
                        : 'bg-[#FF7533]'
                    }`}
                  />
                </div>
                <div className="font-display mt-2 text-sm font-bold text-white group-hover:text-[#C8FF2E]">
                  LADBS Data Request
                </div>
                <div className="mt-0.5 font-mono text-[10.5px] text-zinc-400">
                  Transmit RY {activeBuilding.reportingYear}
                </div>
              </a>
            </div>
          </div>
        </section>
      </main>
    </div>
  );
}
