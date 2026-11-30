/**
 * Wattwalk LA EBEWE Chrome /judge filing desk: live Firestore dossier sync, hybrid Chrome
 * Gemini Nano + cloud executive brief/nameplate audit, privacy ledger, and ESPM 3-gate export.
 */

import { useEffect, useId, useMemo, useRef, useState } from 'react';
import { collection, onSnapshot, query, where } from 'firebase/firestore';
import { IMMUTABLE_DEMO_BUILDING, IMMUTABLE_DEMO_RECEIPTS } from './data/demoBuilding';
import { initFirebaseContext, type FirebaseContext } from './services/firebase';
import {
  generateExecutiveBrief,
  inspectSampleNameplateHybrid,
  renderSyntheticChillerPlateBase64,
  type ExecutiveBriefResult,
  type NameplateInspectionResult,
  type WebHybridMode,
} from './services/hybridAI';
import { buildMeterTSVs, buildPropertyCSV, downloadCSV } from './services/espmExport';
import type { EBEWEBuilding, PhysicalMeterScan, PrivacyReceipt } from './types/ebewe';

type ThemeMode = 'dark' | 'light';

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
      <rect width="64" height="64" rx="16" fill="#111110" />
      <rect x="6" y="6" width="52" height="52" rx="11" stroke="#D99757" strokeWidth="3.8" />
      <path
        d="M16 21L24.5 44L32 26.5L39.5 44L48 21"
        stroke="#F6F3EC"
        strokeWidth="4.8"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  );
}

function ArchitecturalMaquette({
  silhouette = 'tower',
  theme,
  className = 'h-24 w-24',
}: {
  silhouette?: 'tower' | 'pavilion';
  theme: ThemeMode;
  className?: string;
}) {
  const uid = useId().replace(/:/g, '');
  const isDark = theme === 'dark';

  // Elevated basalt faces in dark mode so isometric walls remain legible over #1B1A18
  const topHi = isDark ? '#555149' : '#FFFFFF';
  const topMid = isDark ? '#413E38' : '#F5F2EA';
  const leftWall = isDark ? '#34322D' : '#E5DFD2';
  const rightWall = isDark ? '#282622' : '#C9C1B1';
  const windowFill = isDark ? '#131311' : '#443F38';
  const bevelEdge = isDark ? 'rgba(246, 243, 236, 0.24)' : 'rgba(24, 23, 21, 0.18)';
  const rimAccent = isDark ? '#D99757' : '#B87333';
  const shadowFill = isDark ? 'rgba(0, 0, 0, 0.46)' : 'rgba(24, 23, 21, 0.12)';

  return (
    <svg
      viewBox="0 0 110 104"
      fill="none"
      xmlns="http://www.w3.org/2000/svg"
      className={`shrink-0 ${className}`}
      aria-hidden="true"
    >
      <defs>
        <linearGradient id={`top-${uid}`} x1="0" y1="0" x2="1" y2="1">
          <stop offset="0%" stopColor={topHi} />
          <stop offset="100%" stopColor={topMid} />
        </linearGradient>
      </defs>

      {silhouette === 'tower' ? (
        <g>
          <polygon points="54,92 99,69 62,51 17,74" fill={shadowFill} />
          <polygon
            points="54,94 98,72 54,50 10,72"
            stroke={rimAccent}
            strokeOpacity="0.55"
            strokeWidth="0.9"
            strokeDasharray="3.5 3.5"
          />

          {/* Stepped Podium */}
          <polygon points="22,63 54,79 54,87 22,71" fill={leftWall} stroke={bevelEdge} strokeWidth="0.7" />
          <polygon points="86,63 54,79 54,87 86,71" fill={rightWall} stroke={bevelEdge} strokeWidth="0.7" />
          <polygon points="54,47 86,63 54,79 22,63" fill={topMid} stroke={bevelEdge} strokeWidth="0.7" />

          {/* Commercial Shaft */}
          <polygon points="30,30 54,42 54,75 30,63" fill={leftWall} stroke={bevelEdge} strokeWidth="0.7" />
          <polygon points="78,30 54,42 54,75 78,63" fill={rightWall} stroke={bevelEdge} strokeWidth="0.7" />

          {/* Recessed Horizontal Ribbon Windows */}
          {[0, 8, 16].map((yOff) => (
            <g key={yOff}>
              <polygon
                points={`33,${38 + yOff} 51,${47 + yOff} 51,${50.5 + yOff} 33,${41.5 + yOff}`}
                fill={windowFill}
              />
              <polygon
                points={`75,${38 + yOff} 57,${47 + yOff} 57,${50.5 + yOff} 75,${41.5 + yOff}`}
                fill={windowFill}
              />
            </g>
          ))}
          <polygon points="75,38 66,42.5 66,44.3 75,39.8" fill={rimAccent} fillOpacity="0.48" />

          {/* Roof Deck + Copper Parapet */}
          <polygon points="54,18 78,30 54,42 30,30" fill={`url(#top-${uid})`} stroke={bevelEdge} strokeWidth="0.7" />
          <polyline
            points="30,30 54,18 78,30"
            stroke={rimAccent}
            strokeWidth="1.5"
            strokeLinecap="round"
            fill="none"
          />

          {/* Rooftop HVAC Penthouse */}
          <polygon points="44,26 54,31 54,36.5 44,31.5" fill={leftWall} />
          <polygon points="64,26 54,31 54,36.5 64,31.5" fill={rightWall} />
          <polygon points="54,21 64,26 54,31 44,26" fill={rimAccent} />
        </g>
      ) : (
        <g>
          <polygon points="54,88 96,67 60,49 18,70" fill={shadowFill} />
          <polygon points="18,46 54,64 54,82 18,64" fill={leftWall} stroke={bevelEdge} strokeWidth="0.8" />
          <polygon points="90,46 54,64 54,82 90,64" fill={rightWall} stroke={bevelEdge} strokeWidth="0.8" />
          <polygon points="23,53 50,66.5 50,71.5 23,58" fill={windowFill} />
          <polygon points="85,53 58,66.5 58,71.5 85,58" fill={windowFill} />
          <polygon points="54,28 93,47 54,66 15,47" fill={`url(#top-${uid})`} stroke={bevelEdge} strokeWidth="0.9" />
          <polygon points="41,44 54,50.5 54,55 41,48.5" fill={leftWall} />
          <polygon points="67,44 54,50.5 54,55 67,48.5" fill={rightWall} />
          <polygon points="54,37.5 67,44 54,50.5 41,44" fill={rimAccent} />
        </g>
      )}
    </svg>
  );
}

function ComplianceRing({
  passed,
  total = 17,
  size = 50,
}: {
  passed: number;
  total?: number;
  size?: number;
}) {
  const clamped = Math.max(0, Math.min(total, passed));
  const strokeWidth = 4.2;
  const radius = (size - strokeWidth) / 2;
  const circumference = 2 * Math.PI * radius;
  const progress = total > 0 ? clamped / total : 0;
  const dashOffset = circumference * (1 - progress);
  const strokeColor =
    clamped >= total ? 'var(--patina)' : progress >= 0.75 ? 'var(--copper-ink)' : 'var(--brass)';

  return (
    <div
      className="relative inline-flex shrink-0 items-center justify-center"
      style={{ width: size, height: size }}
    >
      <svg width={size} height={size} className="-rotate-90">
        <circle
          cx={size / 2}
          cy={size / 2}
          r={radius}
          fill="none"
          stroke="var(--hairline-strong)"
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
        <span className="font-mono text-xs font-bold tabular-nums" style={{ color: 'var(--ink)' }}>
          {clamped}
        </span>
        <span className="font-mono text-[11px]" style={{ color: 'var(--ink-3)' }}>
          /{total}
        </span>
      </div>
    </div>
  );
}

function EUIBenchmarkRuler({ eui, median = 68 }: { eui: number; median?: number }) {
  const needlePct = Math.min(100, Math.max(0, ((eui - 20) / 80) * 100));
  const medianPct = Math.min(100, Math.max(0, ((median - 20) / 80) * 100)); // 68 -> 60% exact
  const diff = Math.round(((median - eui) / median) * 100);
  const deltaText =
    diff > 0
      ? `${diff}% below LA median`
      : diff < 0
        ? `${Math.abs(diff)}% above LA median`
        : 'At LA peer median';

  return (
    <div className="space-y-2">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <div className="flex items-baseline gap-1.5">
          <span
            className="font-mono text-2xl font-semibold tabular-nums"
            style={{ color: 'var(--ink)' }}
          >
            {eui.toFixed(1)}
          </span>
          <span className="font-mono text-xs" style={{ color: 'var(--ink-2)' }}>
            kBtu/ft²
          </span>
        </div>
        <span
          className="font-serif-display text-sm italic"
          style={{ color: eui <= median ? 'var(--patina)' : 'var(--copper-ink)' }}
        >
          {deltaText}
        </span>
      </div>

      {/* True linear-scale tick marks: 20 @ 0%, 50 @ 37.5%, 68 Med @ 60%, 100+ @ 100% */}
      <div
        className="relative h-4 font-mono text-[11px] font-medium tabular-nums"
        style={{ color: 'var(--ink-3)' }}
      >
        <span className="absolute left-0 top-0">20</span>
        <span className="absolute top-0 -translate-x-1/2" style={{ left: '37.5%' }}>
          50
        </span>
        <span className="absolute top-0 -translate-x-1/2" style={{ left: `${medianPct}%` }}>
          68 Med
        </span>
        <span className="absolute right-0 top-0">100+</span>
      </div>

      <div className="relative flex h-4 items-center">
        <div
          className="h-1.5 w-full rounded-full"
          style={{
            background:
              'linear-gradient(90deg, var(--patina) 0%, var(--ink-3) 54%, #B87333 100%)',
          }}
        />
        {/* LA Median hairline */}
        <div
          className="absolute top-0.5 h-3 w-0.5"
          style={{ left: `${medianPct}%`, backgroundColor: 'var(--ink-3)' }}
          aria-hidden="true"
        />
        {/* Calibrated ink needle */}
        <div
          className="absolute top-0 h-4 w-1 -translate-x-1/2 rounded-full transition-all duration-500"
          style={{
            left: `${needlePct}%`,
            backgroundColor: 'var(--ink)',
            boxShadow: '0 0 0 1.5px var(--surface)',
          }}
          aria-hidden="true"
        />
      </div>
    </div>
  );
}

function estimateSiteEUI(building: EBEWEBuilding): number {
  const sqft = Math.max(1, building.espmGrossSqFt || building.cbcGrossSqFt);
  const perMeter = new Map<string, { kbtu: number; days: number }>();

  for (const entry of building.billEntries) {
    if (entry.isExcludedSewerOrFire) continue;
    let factor = 0;
    if (entry.provider === 'LADWP_ELECTRIC') {
      factor = 3.412;
    } else if (entry.provider === 'SOCALGAS') {
      factor = 100.0;
    } else {
      continue;
    }
    const key = `${entry.provider}|${entry.meterNumber}`;
    const prev = perMeter.get(key) ?? { kbtu: 0, days: 0 };
    perMeter.set(key, {
      kbtu: prev.kbtu + entry.usage * factor,
      days: prev.days + Math.max(1, entry.daysInPeriod || 30),
    });
  }

  let annualKBtu = 0;
  for (const stats of perMeter.values()) {
    if (stats.days > 0) {
      annualKBtu += (stats.kbtu * 365) / stats.days;
    }
  }
  if (annualKBtu <= 0) return 46.5;
  const raw = annualKBtu / sqft;
  return Math.min(115, Math.max(24, raw));
}

function phaseIIDueDateLabel(normalizedBuildingID: string): string {
  const digits = normalizedBuildingID.replace(/\D/g, '');
  if (!digits) return 'Dec 1, 2026';
  const last = Number(digits[digits.length - 1]);
  if (last === 0 || last === 1) return 'Dec 1, 2026';
  if (last === 2 || last === 3) return 'Dec 1, 2027';
  if (last === 4 || last === 5) return 'Dec 1, 2028';
  if (last === 6 || last === 7) return 'Dec 1, 2029';
  return 'Dec 1, 2030';
}

function formatBriefLines(text: string): string[] {
  return text
    .split('\n')
    .map((line) => line.replace(/\*\*/g, '').replace(/^[\-*•]\s*/, '').trim())
    .filter((line) => line.length > 0);
}

function meterScanCue(scan: PhysicalMeterScan): { label: string; tone: 'patina' | 'brass' } {
  if (scan.status !== 'done') {
    return { label: 'Queued', tone: 'brass' };
  }
  if (scan.confidencePercent >= 85) {
    return { label: 'Verified', tone: 'patina' };
  }
  return { label: 'Verify Serial #', tone: 'brass' };
}

function formatProvider(provider: PhysicalMeterScan['provider']): string {
  switch (provider) {
    case 'LADWP_ELECTRIC':
      return 'LADWP Electric';
    case 'LADWP_WATER':
      return 'LADWP Water';
    case 'SOCALGAS':
      return 'SoCalGas';
    case 'SOLAR_PV':
      return 'Solar PV';
  }
}

export default function App() {
  const [theme, setTheme] = useState<ThemeMode>(() => {
    if (typeof window === 'undefined') return 'dark';
    const param = new URLSearchParams(window.location.search).get('mode');
    if (param === 'light' || param === 'dark') return param;
    const stored = window.localStorage.getItem('wattwalk-theme');
    return stored === 'light' ? 'light' : 'dark';
  });
  const [fb, setFb] = useState<FirebaseContext | null>(null);
  const [syncError, setSyncError] = useState<string | null>(null);
  const [workspaceCode, setWorkspaceCode] = useState('la-ebewe-demo');
  const [debouncedWorkspaceCode, setDebouncedWorkspaceCode] = useState('la-ebewe-demo');
  const [buildings, setBuildings] = useState<EBEWEBuilding[]>([IMMUTABLE_DEMO_BUILDING]);
  const [receipts, setReceipts] = useState<PrivacyReceipt[]>(IMMUTABLE_DEMO_RECEIPTS);
  const [selectedId, setSelectedId] = useState<string>(IMMUTABLE_DEMO_BUILDING.id);
  const [brief, setBrief] = useState<ExecutiveBriefResult | null>(null);
  const [briefLoading, setBriefLoading] = useState(false);
  const [briefMode, setBriefMode] = useState<WebHybridMode>('PREFER_ON_DEVICE');
  const [nanoProgress, setNanoProgress] = useState<number | null>(null);
  const [plateCheck, setPlateCheck] = useState<NameplateInspectionResult | null>(null);
  const [plateLoading, setPlateLoading] = useState(false);
  const [phaseIITab, setPhaseIITab] = useState<'equipment' | 'water_rcx' | 'ecms' | 'solar'>('equipment');
  const [copiedKey, setCopiedKey] = useState<string | null>(null);
  const [copiedBanner, setCopiedBanner] = useState<string | null>(null);
  const briefRequestIdRef = useRef(0);
  const copyTimerRef = useRef<number | null>(null);

  useEffect(() => {
    document.documentElement.dataset.mode = theme;
    window.localStorage.setItem('wattwalk-theme', theme);
  }, [theme]);

  useEffect(() => {
    const timer = window.setTimeout(() => {
      setDebouncedWorkspaceCode(workspaceCode.trim() || 'la-ebewe-demo');
    }, 350);
    return () => window.clearTimeout(timer);
  }, [workspaceCode]);

  useEffect(() => {
    let active = true;
    void initFirebaseContext()
      .then((ctx) => {
        if (active) setFb(ctx);
      })
      .catch(() => {
        if (active) setSyncError('Firebase initialization unavailable. Showing cached dossier.');
      });
    return () => {
      active = false;
      if (copyTimerRef.current !== null) {
        window.clearTimeout(copyTimerRef.current);
      }
    };
  }, []);

  useEffect(() => {
    if (!fb?.configured || !fb.db) return;
    setSyncError(null);

    const buildingsQ = query(
      collection(fb.db, 'buildings'),
      where('workspaceCode', '==', debouncedWorkspaceCode)
    );
    const unsubBuildings = onSnapshot(
      buildingsQ,
      (snap) => {
        setSyncError(null);
        const rawRemote = snap.docs.map((d) => d.data() as EBEWEBuilding);
        const dossierScore = (b: EBEWEBuilding) =>
          (b.billEntries?.length ?? 0) +
          (b.meterScans?.length ?? 0) * 5 +
          (b.equipmentInventory?.length ?? 0) * 3 +
          (b.ashraeMeasures?.length ?? 0) * 4 +
          (b.privacyReceipts?.length ?? 0) * 2 +
          (b.crossCheckAudit ? 12 : 0) +
          (b.solarAssessment ? 6 : 0);
        const deduped = new Map<string, EBEWEBuilding>();
        for (const b of rawRemote) {
          const key = (b.normalizedBuildingID || b.buildingName || b.id).trim().toLowerCase();
          const prev = deduped.get(key);
          if (!prev) {
            deduped.set(key, b);
          } else {
            const diff = dossierScore(b) - dossierScore(prev);
            if (diff > 0 || (diff === 0 && (b.updatedAt || '') > (prev.updatedAt || ''))) {
              deduped.set(key, b);
            }
          }
        }
        const remote = Array.from(deduped.values()).sort(
          (a, b) => dossierScore(b) - dossierScore(a) || (b.updatedAt || '').localeCompare(a.updatedAt || '')
        );
        if (remote.length > 0) {
          setBuildings(remote);
          setSelectedId((prev) => (remote.some((b) => b.id === prev) ? prev : remote[0].id));
        } else {
          setBuildings([IMMUTABLE_DEMO_BUILDING]);
          setSelectedId(IMMUTABLE_DEMO_BUILDING.id);
        }
      },
      (err) => {
        setSyncError(`Firestore buildings listener degraded (${err.code || 'offline'}). Showing cached dossier.`);
      }
    );

    const receiptsQ = query(
      collection(fb.db, 'privacyReceipts'),
      where('workspaceCode', '==', debouncedWorkspaceCode)
    );
    const unsubReceipts = onSnapshot(
      receiptsQ,
      (snap) => {
        const remote = snap.docs.map((d) => d.data() as PrivacyReceipt);
        setReceipts(remote.length > 0 ? remote : IMMUTABLE_DEMO_RECEIPTS);
      },
      (err) => {
        setSyncError((prev) => prev ?? `Firestore receipts listener degraded (${err.code || 'offline'}).`);
      }
    );

    return () => {
      unsubBuildings();
      unsubReceipts();
    };
  }, [fb, debouncedWorkspaceCode]);

  const activeBuilding = useMemo(
    () => buildings.find((b) => b.id === selectedId) ?? buildings[0] ?? IMMUTABLE_DEMO_BUILDING,
    [buildings, selectedId]
  );

  const buildingReceipts = useMemo(() => {
    const matching = receipts.filter((r) => r.buildingId === activeBuilding.id);
    if (matching.length > 0) return matching;
    return activeBuilding.privacyReceipts ?? [];
  }, [receipts, activeBuilding]);

  const meterTSVs = useMemo(() => buildMeterTSVs(activeBuilding), [activeBuilding]);

  const meterSummaries = useMemo(() => {
    const map = new Map<
      string,
      { totalUsage: number; unit: string; multiplier: number; provider: string }
    >();
    for (const entry of activeBuilding.billEntries.filter((e) => !e.isExcludedSewerOrFire)) {
      const key = `${entry.provider} | ${entry.meterNumber} (${entry.unit})`;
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

  const cloudModelName = fb?.cloudModelName ?? 'gemini-4-neon';

  async function handleGenerateBrief() {
    const reqId = ++briefRequestIdRef.current;
    setBriefLoading(true);
    setBrief({
      text: '',
      inferenceSource: briefMode === 'PREFER_IN_CLOUD' ? 'IN_CLOUD' : 'ON_DEVICE',
      modelLabel: 'Streaming...',
      latencyMs: 0,
    });
    try {
      const res = await generateExecutiveBrief(fb?.app ?? null, cloudModelName, activeBuilding, {
        mode: briefMode,
        onStreamChunk: (accumulated) => {
          if (briefRequestIdRef.current !== reqId) return;
          setBrief((prev) => ({
            text: accumulated,
            inferenceSource: prev?.inferenceSource ?? 'ON_DEVICE',
            modelLabel: 'Streaming...',
            latencyMs: prev?.latencyMs ?? 0,
          }));
        },
        onDeviceDownloadProgress: (pct) => {
          if (briefRequestIdRef.current !== reqId) return;
          setNanoProgress(pct < 100 ? pct : null);
        },
      });
      if (briefRequestIdRef.current === reqId) {
        setBrief(res);
      }
    } finally {
      if (briefRequestIdRef.current === reqId) {
        setNanoProgress(null);
        setBriefLoading(false);
      }
    }
  }

  async function handleInspectSamplePlate() {
    setPlateLoading(true);
    try {
      const base64 = renderSyntheticChillerPlateBase64();
      const res = await inspectSampleNameplateHybrid(
        fb?.app ?? null,
        cloudModelName,
        base64,
        (pct) => setNanoProgress(pct < 100 ? pct : null)
      );
      setPlateCheck(res);
    } finally {
      setNanoProgress(null);
      setPlateLoading(false);
    }
  }

  async function handleCopy(key: string, label: string, text: string) {
    try {
      if (!navigator.clipboard?.writeText) {
        setCopiedBanner(`Clipboard unavailable in this context for ${label}.`);
        return;
      }
      await navigator.clipboard.writeText(text);
      setCopiedKey(key);
      setCopiedBanner(`Copied ${label} to clipboard.`);
      if (copyTimerRef.current !== null) {
        window.clearTimeout(copyTimerRef.current);
      }
      copyTimerRef.current = window.setTimeout(() => {
        setCopiedKey((prev) => (prev === key ? null : prev));
        setCopiedBanner((prev) => (prev === `Copied ${label} to clipboard.` ? null : prev));
      }, 2400);
    } catch {
      setCopiedBanner(`Could not copy ${label} to clipboard.`);
    }
  }

  const activePassedRules = Math.max(
    0,
    17 - activeBuilding.blockerCount - activeBuilding.warningCount
  );
  const estimatedEUI = useMemo(() => estimateSiteEUI(activeBuilding), [activeBuilding]);

  return (
    <div className="min-h-screen" style={{ color: 'var(--ink)' }}>
      {/* Floating Copy Toast (Accessible, Viewport-Anchored) */}
      {copiedBanner && (
        <div
          role="status"
          aria-live="polite"
          className="ww-card ww-fade-up fixed right-6 top-20 z-40 flex items-center gap-2.5 rounded-2xl px-4 py-3 font-mono text-xs font-semibold backdrop-blur-xl"
          style={{ borderColor: 'var(--patina)', color: 'var(--ink)' }}
        >
          <span
            className="h-2 w-2 shrink-0 rounded-full"
            style={{ backgroundColor: 'var(--patina)' }}
          />
          <span>{copiedBanner}</span>
        </div>
      )}

      {/* Architectural Filing Desk Masthead */}
      <header
        className="sticky top-0 z-30 border-b backdrop-blur-2xl"
        style={{
          backgroundColor: 'var(--header-bg)',
          borderColor: 'var(--hairline)',
        }}
      >
        <div className="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-4 px-6 py-3.5">
          <div className="flex items-center gap-3.5">
            <WattwalkLogo size={36} />
            <div>
              <div className="flex flex-wrap items-center gap-2.5">
                <h1 className="font-serif-display text-2xl font-medium tracking-tight">
                  Wattwalk
                </h1>
                <span
                  className="rounded-md border px-2 py-0.5 font-mono text-[11px] font-semibold uppercase tracking-wider"
                  style={{
                    borderColor: 'var(--hairline-strong)',
                    backgroundColor: 'var(--copper-soft)',
                    color: 'var(--copper-ink)',
                  }}
                >
                  LA EBEWE Filing Desk
                </span>
              </div>
              <p className="text-xs" style={{ color: 'var(--ink-2)' }}>
                iOS Field Instrument + Chrome Gemini Nano / Firebase AI Logic (
                <span className="font-mono" style={{ color: 'var(--silver)' }}>
                  {cloudModelName}
                </span>
                )
              </p>
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-2.5">
            {/* Live Sync Status Pill */}
            <span
              className="inline-flex items-center gap-2.5 rounded-full border px-3.5 py-1.5 font-mono text-[11px] font-semibold"
              style={
                syncError
                  ? {
                      borderColor: 'var(--brass)',
                      backgroundColor: 'var(--brass-soft)',
                      color: 'var(--brass)',
                    }
                  : fb?.configured
                    ? {
                        borderColor: 'var(--patina)',
                        backgroundColor: 'var(--patina-soft)',
                        color: 'var(--patina)',
                      }
                    : {
                        borderColor: 'var(--hairline-strong)',
                        backgroundColor: 'var(--surface-2)',
                        color: 'var(--ink-2)',
                      }
              }
            >
              <span
                className={`relative h-2 w-2 rounded-full ${fb?.configured && !syncError ? 'ww-radar' : ''}`}
                style={{
                  backgroundColor: syncError
                    ? 'var(--brass)'
                    : fb?.configured
                      ? 'var(--patina)'
                      : 'var(--ink-3)',
                  color: syncError ? 'var(--brass)' : 'var(--patina)',
                }}
              />
              {syncError ? 'SYNC DEGRADED' : fb?.configured ? 'FIRESTORE LIVE' : 'LOCAL PREVIEW'}
            </span>

            {/* Workspace Input with Copper Focus Ring */}
            <label
              className="flex items-center gap-2 rounded-full border px-3.5 py-1.5 text-xs transition focus-within:ring-2 focus-within:ring-[var(--copper-ink)]"
              style={{
                borderColor: 'var(--hairline-strong)',
                backgroundColor: 'var(--surface)',
              }}
            >
              <span
                className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                style={{ color: 'var(--ink-3)' }}
              >
                WS
              </span>
              <input
                value={workspaceCode}
                onChange={(e) => setWorkspaceCode(e.target.value)}
                placeholder="la-ebewe-demo"
                aria-label="Workspace sync code"
                className="w-32 bg-transparent font-mono text-xs font-semibold focus:outline-none"
                style={{ color: 'var(--ink)' }}
              />
            </label>

            {/* Dark Basalt / Light Limestone Switcher */}
            <button
              type="button"
              onClick={() => setTheme((prev) => (prev === 'dark' ? 'light' : 'dark'))}
              className="inline-flex h-9 items-center gap-1.5 rounded-full border px-3.5 font-mono text-[11px] font-semibold transition"
              style={{
                borderColor: 'var(--hairline-strong)',
                backgroundColor: 'var(--surface)',
                color: 'var(--ink)',
              }}
              aria-label={`Switch to ${theme === 'dark' ? 'Light Limestone' : 'Dark Basalt'} mode`}
            >
              <span>{theme === 'dark' ? 'Limestone' : 'Basalt'}</span>
            </button>
          </div>
        </div>
      </header>

      <main className="mx-auto grid max-w-7xl gap-6 px-6 py-7 lg:grid-cols-12">
        {/* Sync Warning Banner */}
        {syncError && (
          <div
            role="alert"
            className="flex flex-wrap items-center justify-between gap-3 rounded-2xl border px-4 py-3 text-xs lg:col-span-12"
            style={{
              borderColor: 'var(--brass)',
              backgroundColor: 'var(--brass-soft)',
              color: 'var(--ink)',
            }}
          >
            <span className="font-medium">{syncError}</span>
            <button
              type="button"
              onClick={() => setSyncError(null)}
              className="rounded-full px-3 py-1 font-mono text-[11px] font-semibold"
              style={{ backgroundColor: 'var(--brass-fill)', color: 'var(--brass-ink)' }}
            >
              Dismiss
            </button>
          </div>
        )}

        {/* Left Rail: Active Dossiers + Hybrid Routing Matrix */}
        <aside className="space-y-4 lg:col-span-4">
          <div className="flex items-center justify-between gap-2">
            <h2
              className="font-mono text-[11px] font-semibold uppercase tracking-[0.14em]"
              style={{ color: 'var(--ink-2)' }}
            >
              Active Dossiers ({buildings.length})
            </h2>
            <button
              type="button"
              onClick={() => {
                setBuildings([IMMUTABLE_DEMO_BUILDING]);
                setReceipts(IMMUTABLE_DEMO_RECEIPTS);
                setSelectedId(IMMUTABLE_DEMO_BUILDING.id);
                setBrief(null);
              }}
              className="rounded-full border px-3 py-1 font-mono text-[11px] font-semibold transition hover:opacity-90"
              style={{
                borderColor: 'var(--hairline-strong)',
                backgroundColor: 'var(--surface)',
                color: 'var(--ink)',
              }}
            >
              Load Judge Demo
            </button>
          </div>

          <div className="space-y-3">
            {buildings.map((b, idx) => {
              const isSelected = b.id === activeBuilding.id;
              const passed = Math.max(0, 17 - b.blockerCount - b.warningCount);
              return (
                <button
                  key={b.id}
                  type="button"
                  aria-pressed={isSelected}
                  onClick={() => {
                    briefRequestIdRef.current += 1;
                    setBriefLoading(false);
                    setSelectedId(b.id);
                    setBrief(null);
                  }}
                  className="ww-card group w-full rounded-2xl p-4 text-left transition-all duration-200 hover:-translate-y-0.5"
                  style={{
                    borderColor: isSelected ? 'var(--copper-ink)' : 'var(--hairline)',
                  }}
                >
                  <div className="flex items-start justify-between gap-3">
                    <div className="min-w-0 flex-1">
                      <div className="flex flex-wrap items-center gap-1.5">
                        <span
                          className="rounded-md px-1.5 py-0.5 font-mono text-[11px] font-semibold tabular-nums"
                          style={{
                            backgroundColor: 'var(--copper-soft)',
                            color: 'var(--copper-ink)',
                          }}
                        >
                          {b.normalizedBuildingID}
                        </span>
                        <span
                          className="rounded-md px-1.5 py-0.5 font-mono text-[11px] font-semibold uppercase"
                          style={{
                            backgroundColor: 'var(--silver-soft)',
                            color: 'var(--silver)',
                          }}
                        >
                          {b.updatedByPlatform === 'ios' ? 'iOS Sync' : b.updatedByPlatform}
                        </span>
                      </div>
                      <div
                        className="font-serif-display mt-2 truncate text-lg font-medium"
                        style={{ color: 'var(--ink)' }}
                      >
                        {b.buildingName}
                      </div>
                      <div className="mt-0.5 truncate text-xs" style={{ color: 'var(--ink-2)' }}>
                        {b.address}, LA {b.postalCode}
                      </div>
                    </div>

                    <ArchitecturalMaquette
                      silhouette={idx % 2 === 0 ? 'tower' : 'pavilion'}
                      theme={theme}
                      className="h-16 w-16"
                    />
                  </div>

                  <div className="ww-perforated mt-3.5 flex flex-wrap items-center gap-2 pt-3 font-mono text-[11px] font-semibold">
                    <span
                      className="rounded-full px-2.5 py-0.5"
                      style={
                        b.blockerCount === 0
                          ? { backgroundColor: 'var(--patina-soft)', color: 'var(--patina)' }
                          : { backgroundColor: 'var(--crimson-soft)', color: 'var(--crimson)' }
                      }
                    >
                      {b.blockerCount} Blockers
                    </span>
                    <span
                      className="rounded-full px-2.5 py-0.5"
                      style={{ backgroundColor: 'var(--brass-soft)', color: 'var(--brass)' }}
                    >
                      {b.warningCount} Warn
                    </span>
                    <span
                      className="ml-auto tabular-nums"
                      style={{ color: 'var(--ink-2)' }}
                    >
                      {b.cbcGrossSqFt.toLocaleString()} ft² · {passed}/17
                    </span>
                  </div>
                </button>
              );
            })}
          </div>

          {/* 3-Tier Hybrid AI Routing Matrix */}
          <div className="ww-card rounded-2xl p-5">
            <h3
              className="font-mono text-[11px] font-semibold uppercase tracking-[0.14em]"
              style={{ color: 'var(--ink-2)' }}
            >
              Hybrid AI Routing Matrix
            </h3>
            <div className="mt-4 space-y-3.5 text-xs">
              <div className="flex items-start gap-2.5">
                <span
                  className="mt-1.5 h-2 w-2 shrink-0 rounded-full"
                  style={{ backgroundColor: 'var(--patina)' }}
                />
                <div>
                  <div className="font-mono text-[11px] font-semibold" style={{ color: 'var(--patina)' }}>
                    PREFER_ON_DEVICE · $0
                  </div>
                  <p className="mt-0.5 leading-relaxed" style={{ color: 'var(--ink-2)' }}>
                    Apple Foundation Models on iOS and Chrome Gemini Nano on desktop.
                  </p>
                </div>
              </div>
              <div className="flex items-start gap-2.5">
                <span
                  className="mt-1.5 h-2 w-2 shrink-0 rounded-full"
                  style={{ backgroundColor: 'var(--enclave)' }}
                />
                <div>
                  <div className="font-mono text-[11px] font-semibold" style={{ color: 'var(--enclave)' }}>
                    ONLY_ON_DEVICE · 0B CLOUD
                  </div>
                  <p className="mt-0.5 leading-relaxed" style={{ color: 'var(--ink-2)' }}>
                    Tenant lease and CISR PII scrubbing locked strictly inside local hardware.
                  </p>
                </div>
              </div>
              <div className="flex items-start gap-2.5">
                <span
                  className="mt-1.5 h-2 w-2 shrink-0 rounded-full"
                  style={{ backgroundColor: 'var(--silver)' }}
                />
                <div>
                  <div className="font-mono text-[11px] font-semibold" style={{ color: 'var(--silver)' }}>
                    ONLY_IN_CLOUD · {cloudModelName}
                  </div>
                  <p className="mt-0.5 leading-relaxed" style={{ color: 'var(--ink-2)' }}>
                    Walkthrough video cross-check, multi-page PDF parsing, and DQC templates.
                  </p>
                </div>
              </div>
            </div>
          </div>
        </aside>

        {/* Right Command Desk */}
        <section className="space-y-5 lg:col-span-8">
          {/* Architectural Dossier Hero with Freestanding 3D Maquette & True-Scale EUI Ruler */}
          <div className="ww-card ww-fade-up rounded-3xl p-6">
            <div className="flex flex-wrap items-start justify-between gap-4">
              <div className="min-w-0 flex-1">
                <div className="flex flex-wrap items-center gap-2">
                  <span
                    className="rounded-md px-2 py-0.5 font-mono text-[11px] font-semibold"
                    style={{ backgroundColor: 'var(--copper-soft)', color: 'var(--copper-ink)' }}
                  >
                    RY {activeBuilding.reportingYear}
                  </span>
                  <span
                    className="font-mono text-[11px] uppercase tracking-wider"
                    style={{ color: 'var(--ink-2)' }}
                  >
                    {activeBuilding.primaryType.replace(/_/g, ' ')} · {activeBuilding.address}, LA{' '}
                    {activeBuilding.postalCode}
                  </span>
                </div>
                <h2 className="font-serif-display mt-2 text-3xl font-medium tracking-tight">
                  {activeBuilding.buildingName}
                </h2>
                <div className="mt-3 flex flex-wrap items-center gap-2.5">
                  <span className="ww-sovereign-seal font-mono text-[11px] font-semibold tracking-wider">
                    0B PII · ENCLAVE VERIFIED
                  </span>
                  <div
                    className="inline-flex items-center gap-2 rounded-lg border px-2.5 py-1 font-mono text-[11px]"
                    style={{
                      borderColor: 'var(--hairline-strong)',
                      backgroundColor: 'var(--surface-2)',
                    }}
                  >
                    <span style={{ color: 'var(--ink-3)' }}>LADBS ID</span>
                    <span className="font-semibold tabular-nums" style={{ color: 'var(--ink)' }}>
                      {activeBuilding.normalizedBuildingID}
                    </span>
                    <button
                      type="button"
                      onClick={() =>
                        handleCopy(
                          'building-id',
                          `LADBS ID ${activeBuilding.normalizedBuildingID}`,
                          activeBuilding.normalizedBuildingID
                        )
                      }
                      className="rounded-md px-2 py-0.5 text-[11px] font-semibold transition"
                      style={{
                        backgroundColor: 'var(--copper-soft)',
                        color: 'var(--copper-ink)',
                      }}
                    >
                      {copiedKey === 'building-id' ? 'Copied' : 'Copy'}
                    </button>
                  </div>
                </div>
              </div>

              <div className="flex items-center gap-3">
                <ArchitecturalMaquette silhouette="tower" theme={theme} className="h-24 w-24" />
                <ComplianceRing passed={activePassedRules} size={58} />
              </div>
            </div>

            {/* True-Scale Linear EUI Benchmark Ruler */}
            <div className="ww-perforated mt-5 pt-5">
              <EUIBenchmarkRuler eui={estimatedEUI} />
            </div>

            {/* Collision-Free Architectural Ledger Strip */}
            <div className="ww-perforated mt-5 grid grid-cols-2 gap-3 pt-5 sm:grid-cols-4">
              <div className="ww-subpanel rounded-2xl px-3.5 py-3">
                <div
                  className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                  style={{ color: 'var(--ink-3)' }}
                >
                  CBC / ESPM
                </div>
                <div className="font-mono mt-1 text-base font-semibold tabular-nums">
                  {activeBuilding.cbcGrossSqFt.toLocaleString()} ft²
                </div>
                <div className="font-mono text-[11px] tabular-nums" style={{ color: 'var(--ink-2)' }}>
                  ESPM {activeBuilding.espmGrossSqFt.toLocaleString()} ft²
                </div>
              </div>

              <div className="ww-subpanel rounded-2xl px-3.5 py-3">
                <div
                  className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                  style={{ color: 'var(--ink-3)' }}
                >
                  Meters Scanned
                </div>
                <div
                  className="font-mono mt-1 text-base font-semibold tabular-nums"
                  style={{ color: 'var(--patina)' }}
                >
                  {activeBuilding.meterScans.length}
                </div>
                <div className="font-mono text-[11px]" style={{ color: 'var(--ink-2)' }}>
                  Apple FM ($0)
                </div>
              </div>

              <div className="ww-subpanel rounded-2xl px-3.5 py-3">
                <div
                  className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                  style={{ color: 'var(--ink-3)' }}
                >
                  Bill Periods
                </div>
                <div
                  className="font-mono mt-1 text-base font-semibold tabular-nums"
                  style={{ color: 'var(--silver)' }}
                >
                  {activeBuilding.billEntries.length}
                </div>
                <div className="font-mono text-[11px]" style={{ color: 'var(--ink-2)' }}>
                  Multi-page PDF
                </div>
              </div>

              <div className="ww-subpanel rounded-2xl px-3.5 py-3">
                <div
                  className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                  style={{ color: 'var(--ink-3)' }}
                >
                  3-Gate Filing
                </div>
                <div
                  className="font-mono mt-1 text-base font-semibold tabular-nums"
                  style={{ color: 'var(--copper-ink)' }}
                >
                  {gatesCompleted} / 3
                </div>
                <div className="font-mono text-[11px]" style={{ color: 'var(--ink-2)' }}>
                  Due June 1
                </div>
              </div>
            </div>
          </div>

          {/* 1. Chrome Hybrid AI Executive Brief */}
          <div className="ww-card ww-fade-up rounded-3xl p-6">
            <div className="flex flex-wrap items-center justify-between gap-4">
              <div className="min-w-0">
                <div className="flex flex-wrap items-center gap-2 font-mono text-[11px] font-semibold uppercase tracking-wider">
                  <span style={{ color: 'var(--patina)' }}>{briefMode}</span>
                  <span style={{ color: 'var(--ink-3)' }}>/</span>
                  <span style={{ color: 'var(--ink-2)' }}>
                    Chrome Gemini Nano to {cloudModelName}
                  </span>
                </div>
                <h3 className="font-serif-display mt-1 text-xl font-medium">
                  Chrome Hybrid AI Executive Compliance Brief
                </h3>
              </div>
              <div className="flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  onClick={handleInspectSamplePlate}
                  disabled={plateLoading}
                  className="inline-flex items-center gap-1.5 rounded-full border px-4 py-2 font-mono text-[11px] font-semibold transition disabled:opacity-50"
                  style={{
                    borderColor: 'var(--hairline-strong)',
                    backgroundColor: 'var(--surface-2)',
                    color: 'var(--ink)',
                  }}
                >
                  <span>{plateLoading ? 'Checking Plate...' : 'Verify Chiller Plate'}</span>
                </button>
                <button
                  type="button"
                  onClick={handleGenerateBrief}
                  disabled={briefLoading}
                  className="montana-copper inline-flex items-center gap-2 rounded-full px-5 py-2.5 text-xs font-semibold disabled:opacity-50"
                >
                  <span>{briefLoading ? 'Streaming Brief...' : 'Generate Executive Brief'}</span>
                  <span aria-hidden="true">→</span>
                </button>
              </div>
            </div>

            <div className="mt-3 flex flex-wrap items-center gap-2">
              {(['PREFER_ON_DEVICE', 'PREFER_IN_CLOUD', 'ONLY_ON_DEVICE'] as WebHybridMode[]).map((m) => (
                <button
                  key={m}
                  type="button"
                  onClick={() => setBriefMode(m)}
                  className="rounded-full border px-3 py-1 font-mono text-[11px] font-semibold transition"
                  style={
                    briefMode === m
                      ? {
                          borderColor: 'var(--patina)',
                          backgroundColor: 'var(--patina-soft)',
                          color: 'var(--patina)',
                        }
                      : {
                          borderColor: 'var(--hairline-strong)',
                          backgroundColor: 'var(--surface-2)',
                          color: 'var(--ink-2)',
                        }
                  }
                >
                  {m}
                </button>
              ))}
              {nanoProgress !== null && (
                <span className="font-mono text-[11px]" style={{ color: 'var(--brass)' }}>
                  Chrome Nano download: {nanoProgress}%
                </span>
              )}
            </div>

            {plateCheck && (
              <div className="ww-subpanel mt-4 flex flex-wrap items-center justify-between gap-3 rounded-2xl px-4 py-3 text-xs">
                <div>
                  <span className="font-mono font-semibold" style={{ color: 'var(--patina)' }}>
                    {plateCheck.inferenceSource} · {plateCheck.modelLabel} · {plateCheck.latencyMs}ms
                  </span>
                  <div className="mt-1 font-mono text-[11px]" style={{ color: 'var(--ink)' }}>
                    {plateCheck.tagName} · {plateCheck.manufacturer} {plateCheck.modelNumber} · {plateCheck.capacityLabel} · VFD: {plateCheck.hasVFD ? 'Yes' : 'No'}
                  </div>
                </div>
                {plateCheck.note && (
                  <span className="text-[11px]" style={{ color: 'var(--ink-2)' }}>
                    {plateCheck.note}
                  </span>
                )}
              </div>
            )}

            {brief && (
              <div className="ww-subpanel mt-5 space-y-3.5 rounded-2xl p-4">
                <div
                  className="flex flex-wrap items-center justify-between gap-2 border-b pb-3"
                  style={{ borderColor: 'var(--hairline)' }}
                >
                  <span
                    className="inline-flex items-center gap-1.5 rounded-full px-3 py-1 font-mono text-[11px] font-semibold"
                    style={
                      brief.inferenceSource === 'ON_DEVICE'
                        ? { backgroundColor: 'var(--patina-soft)', color: 'var(--patina)' }
                        : brief.inferenceSource === 'IN_CLOUD'
                          ? { backgroundColor: 'var(--silver-soft)', color: 'var(--silver)' }
                          : { backgroundColor: 'var(--brass-soft)', color: 'var(--brass)' }
                    }
                  >
                    {brief.inferenceSource} · {brief.modelLabel} · {brief.latencyMs}ms
                  </span>
                  <button
                    type="button"
                    onClick={() => handleCopy('brief', 'Executive Brief', brief.text)}
                    className="rounded-full border px-3 py-1 font-mono text-[11px] font-semibold transition"
                    style={{ borderColor: 'var(--hairline-strong)', color: 'var(--ink)' }}
                  >
                    {copiedKey === 'brief' ? 'Copied' : 'Copy'}
                  </button>
                </div>

                <ul className="space-y-2.5 text-sm leading-relaxed" style={{ color: 'var(--ink)' }}>
                  {formatBriefLines(brief.text).map((line, idx) => (
                    <li key={idx} className="flex items-start gap-3">
                      <span
                        className="mt-2 h-1.5 w-1.5 shrink-0 rounded-full"
                        style={{ backgroundColor: 'var(--copper-ink)' }}
                      />
                      <span>{line.replace(/^[•\-*]\s*/, '')}</span>
                    </li>
                  ))}
                </ul>

                {brief.note && (
                  <p
                    className="rounded-xl border px-3.5 py-2.5 text-xs"
                    style={{ borderColor: 'var(--hairline)', color: 'var(--ink-2)' }}
                  >
                    {brief.note}
                  </p>
                )}
              </div>
            )}
          </div>

          {/* 2. Synced On-Device Meter Plate Scans */}
          <div className="ww-card ww-fade-up rounded-3xl p-6">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <span
                  className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                  style={{ color: 'var(--patina)' }}
                >
                  PREFER_ON_DEVICE / VISION OCR + APPLE FM ($0)
                </span>
                <h3 className="font-serif-display mt-1 text-xl font-medium">
                  Synced On-Device Meter Plates ({activeBuilding.meterScans.length})
                </h3>
              </div>
            </div>

            {activeBuilding.meterScans.length === 0 ? (
              <p className="mt-3 text-xs" style={{ color: 'var(--ink-2)' }}>
                No physical meter plates synced yet from iOS Step 2A.
              </p>
            ) : (
              <div className="mt-4">
                {activeBuilding.meterScans.map((scan) => {
                  const cue = meterScanCue(scan);
                  return (
                    <div
                      key={scan.id}
                      className="flex items-center justify-between gap-4 border-b py-3 first:pt-0 last:border-b-0 last:pb-0"
                      style={{ borderColor: 'var(--hairline)' }}
                    >
                      <div className="min-w-0">
                        <div className="flex flex-wrap items-center gap-2">
                          <span className="font-mono text-sm font-semibold tabular-nums">
                            {scan.meterSerialNumber}
                          </span>
                          <span
                            className="rounded-md px-2 py-0.5 font-mono text-[11px] font-semibold"
                            style={{
                              backgroundColor: 'var(--copper-soft)',
                              color: 'var(--copper-ink)',
                            }}
                          >
                            {formatProvider(scan.provider)}
                          </span>
                        </div>
                        <p className="mt-0.5 truncate text-xs" style={{ color: 'var(--ink-2)' }}>
                          {scan.locationNote} · {scan.telemetry.modelName} ({scan.telemetry.costLabel}, {scan.telemetry.latencyMs}ms)
                        </p>
                      </div>
                      <span
                        className="shrink-0 whitespace-nowrap rounded-full px-2.5 py-1 text-right font-mono text-[11px] font-semibold"
                        style={
                          cue.tone === 'patina'
                            ? { backgroundColor: 'var(--patina-soft)', color: 'var(--patina)' }
                            : { backgroundColor: 'var(--brass-soft)', color: 'var(--brass)' }
                        }
                      >
                        {cue.label}
                      </span>
                    </div>
                  );
                })}
              </div>
            )}
          </div>

          {/* 3. Multimodal Video Walkthrough Cross-Check */}
          <div className="ww-card ww-fade-up rounded-3xl p-6">
            <div className="flex flex-wrap items-center justify-between gap-4">
              <div className="min-w-0">
                <span
                  className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                  style={{ color: 'var(--silver)' }}
                >
                  ONLY_IN_CLOUD / MULTIMODAL VIDEO AUDIT
                </span>
                <h3 className="font-serif-display mt-1 text-xl font-medium">
                  Walkthrough Video Cross-Check ({cloudModelName})
                </h3>
              </div>

              {activeBuilding.crossCheckAudit && (
                <div className="flex flex-wrap gap-1.5 font-mono text-[11px] font-semibold">
                  <span
                    className="whitespace-nowrap rounded-full px-2.5 py-1"
                    style={{ backgroundColor: 'var(--silver-soft)', color: 'var(--silver)' }}
                  >
                    {activeBuilding.crossCheckAudit.snapshotsReviewedCount} Snapshots
                  </span>
                  <span
                    className="whitespace-nowrap rounded-full px-2.5 py-1"
                    style={{ backgroundColor: 'var(--silver-soft)', color: 'var(--silver)' }}
                  >
                    {activeBuilding.crossCheckAudit.videoReviewed ? '1 Video' : '0 Videos'}
                  </span>
                  <span
                    className="whitespace-nowrap rounded-full px-2.5 py-1"
                    style={{ backgroundColor: 'var(--enclave-soft)', color: 'var(--enclave)' }}
                  >
                    {activeBuilding.crossCheckAudit.tenantDocsKeptOnDeviceCount} Local PII
                  </span>
                </div>
              )}
            </div>

            {activeBuilding.crossCheckAudit ? (
              <div className="mt-4 space-y-3.5">
                <p className="text-xs leading-relaxed" style={{ color: 'var(--ink-2)' }}>
                  {activeBuilding.crossCheckAudit.overallSummary}
                </p>

                <div className="space-y-2.5">
                  {activeBuilding.crossCheckAudit.findings.map((f) => {
                    const accentVar =
                      f.category === 'verified'
                        ? 'var(--patina)'
                        : f.category === 'upgraded'
                          ? 'var(--silver)'
                          : 'var(--brass)';
                    const softVar =
                      f.category === 'verified'
                        ? 'var(--patina-soft)'
                        : f.category === 'upgraded'
                          ? 'var(--silver-soft)'
                          : 'var(--brass-soft)';

                    return (
                      <div
                        key={f.id}
                        className="ww-subpanel rounded-2xl border-l-4 p-4"
                        style={{ borderLeftColor: accentVar }}
                      >
                        <div className="flex flex-wrap items-center justify-between gap-4">
                          <div className="flex flex-wrap items-center gap-2">
                            <span
                              className="rounded-full px-2.5 py-0.5 font-mono text-[11px] font-semibold uppercase"
                              style={{ backgroundColor: softVar, color: accentVar }}
                            >
                              {f.category.replace(/_/g, ' ')}
                            </span>
                            {f.applied && (
                              <span
                                className="rounded-full px-2.5 py-0.5 font-mono text-[11px] font-semibold"
                                style={{
                                  backgroundColor: 'var(--patina-soft)',
                                  color: 'var(--patina)',
                                }}
                              >
                                Applied on iOS
                              </span>
                            )}
                          </div>
                          {f.videoTimestamp && (
                            <span
                              className="shrink-0 whitespace-nowrap rounded-md border px-2 py-0.5 text-right font-mono text-[11px] font-semibold"
                              style={{
                                borderColor: 'var(--hairline-strong)',
                                backgroundColor: 'var(--surface)',
                                color: 'var(--ink)',
                              }}
                            >
                              @ {f.videoTimestamp}
                            </span>
                          )}
                        </div>
                        <h4 className="mt-2 text-sm font-semibold">{f.title}</h4>
                        <p className="mt-1 text-xs leading-relaxed" style={{ color: 'var(--ink-2)' }}>
                          {f.detail}
                        </p>
                      </div>
                    );
                  })}
                </div>
              </div>
            ) : (
              <p className="mt-3 text-xs" style={{ color: 'var(--ink-2)' }}>
                No walkthrough cross-check uploaded yet from iOS.
              </p>
            )}
          </div>

          {/* 4. Synced DQC AI Remediation Plan */}
          {activeBuilding.dqcAIRemediation && (
            <div className="ww-card ww-fade-up rounded-3xl p-6">
              <div className="flex flex-wrap items-center justify-between gap-4">
                <div>
                  <span
                    className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                    style={{ color: 'var(--copper-ink)' }}
                  >
                    DATA QUALITY CHECKER / AI REMEDIATION PLAN
                  </span>
                  <h3 className="font-serif-display mt-1 text-xl font-medium">
                    Synced Remediation Guidance
                  </h3>
                </div>
                <span
                  className="shrink-0 whitespace-nowrap rounded-full px-3 py-1 font-mono text-[11px] font-semibold"
                  style={{ backgroundColor: 'var(--silver-soft)', color: 'var(--silver)' }}
                >
                  {activeBuilding.dqcAIRemediation.usedServerTemplate
                    ? `Template: ${activeBuilding.dqcAIRemediation.templateID}`
                    : activeBuilding.dqcAIRemediation.telemetry.modelName}
                </span>
              </div>

              <div className="ww-subpanel mt-4 rounded-2xl p-4 text-xs leading-relaxed whitespace-pre-line">
                {activeBuilding.dqcAIRemediation.text}
              </div>
            </div>
          )}

          {/* 4B. Compact Phase II ASHRAE Level II & Hybrid Spatial Summary */}
          {(() => {
            const zones = activeBuilding.spatialZones ?? [];
            const equipment = activeBuilding.equipmentInventory ?? [];
            const waterFixtures = activeBuilding.waterFixtures ?? [];
            const rcxFindings = activeBuilding.rcxFindings ?? [];
            const measures = activeBuilding.ashraeMeasures ?? [];

            const condSqFt = zones
              .filter((z) =>
                ['heated_and_cooled', 'heated_only', 'cooled_only'].includes(z.conditioning)
              )
              .reduce((s, z) => s + z.areaSqFt, 0);
            const uncondSqFt = zones
              .filter((z) => z.conditioning === 'unconditioned')
              .reduce((s, z) => s + z.areaSqFt, 0);
            const parkSqFt = zones
              .filter((z) => z.conditioning === 'enclosed_parking')
              .reduce((s, z) => s + z.areaSqFt, 0);
            const totalZoneSqFt = Math.max(1, condSqFt + uncondSqFt + parkSqFt);
            const espmZoneBase = Math.max(1, condSqFt + uncondSqFt);
            const pctConditioned =
              zones.length > 0
                ? Math.round((condSqFt / espmZoneBase) * 100)
                : activeBuilding.useDetails.percentCooled;

            const totalSavings = measures.reduce((s, m) => s + m.annualCostSavingsUSD, 0);
            const totalCapex = measures.reduce((s, m) => s + m.estimatedCapexUSD, 0);
            const blendedPayback = totalSavings > 0 ? totalCapex / totalSavings : 0;
            const totalGHG = measures.reduce((s, m) => s + m.annualMTCO2eReduction, 0);

            return (
              <div className="ww-card ww-fade-up rounded-3xl p-6">
                <div className="flex flex-wrap items-center justify-between gap-4">
                  <div>
                    <span
                      className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                      style={{ color: 'var(--patina)' }}
                    >
                      PHASE II · ASHRAE STD 211 + GUIDELINE 0.2 A/RCX
                    </span>
                    <h3 className="font-serif-display mt-1 text-xl font-medium">
                      Spatial Conditioning & ECM Schedule
                    </h3>
                  </div>
                  <span
                    className="shrink-0 whitespace-nowrap rounded-full px-3 py-1 font-mono text-[11px] font-semibold"
                    style={{ backgroundColor: 'var(--brass-soft)', color: 'var(--brass)' }}
                  >
                    DUE {phaseIIDueDateLabel(activeBuilding.normalizedBuildingID).toUpperCase()}
                  </span>
                </div>

                {/* Proportional Conditioned / Unconditioned / Parking Bar */}
                {zones.length > 0 && (
                  <div className="mt-4 space-y-2">
                    <div className="flex h-3 w-full overflow-hidden rounded-full bg-black/15">
                      {condSqFt > 0 && (
                        <div
                          style={{
                            width: `${(condSqFt / totalZoneSqFt) * 100}%`,
                            backgroundColor: 'var(--patina)',
                          }}
                          title={`Conditioned: ${condSqFt.toLocaleString()} ft2`}
                        />
                      )}
                      {uncondSqFt > 0 && (
                        <div
                          style={{
                            width: `${(uncondSqFt / totalZoneSqFt) * 100}%`,
                            backgroundColor: 'var(--silver)',
                          }}
                          title={`Unconditioned: ${uncondSqFt.toLocaleString()} ft2`}
                        />
                      )}
                      {parkSqFt > 0 && (
                        <div
                          style={{
                            width: `${(parkSqFt / totalZoneSqFt) * 100}%`,
                            backgroundColor: 'var(--brass)',
                          }}
                          title={`Enclosed Parking: ${parkSqFt.toLocaleString()} ft2`}
                        />
                      )}
                    </div>
                    <div
                      className="flex flex-wrap items-center justify-between gap-2 font-mono text-[11px]"
                      style={{ color: 'var(--ink-2)' }}
                    >
                      <span>
                        Conditioned {condSqFt.toLocaleString()} ft² ({pctConditioned}% of ESPM GFA)
                      </span>
                      <span>Uncond. {uncondSqFt.toLocaleString()} ft²</span>
                      <span>Parking {parkSqFt.toLocaleString()} ft² (Carved Out)</span>
                    </div>
                  </div>
                )}

                <div className="mt-4 grid grid-cols-2 gap-2.5 sm:grid-cols-4">
                  <div className="ww-subpanel rounded-2xl p-3">
                    <div className="font-mono text-[10px]" style={{ color: 'var(--ink-3)' }}>
                      FIELD INVENTORY
                    </div>
                    <div className="mt-1 font-mono text-base font-semibold tabular-nums">
                      {equipment.length} Equip · {waterFixtures.length} Water
                    </div>
                    <div className="font-mono text-[11px]" style={{ color: 'var(--brass)' }}>
                      {rcxFindings.length} RCx Findings
                    </div>
                  </div>
                  <div className="ww-subpanel rounded-2xl p-3">
                    <div className="font-mono text-[10px]" style={{ color: 'var(--ink-3)' }}>
                      ANNUAL SAVINGS
                    </div>
                    <div
                      className="mt-1 font-mono text-base font-semibold tabular-nums"
                      style={{ color: 'var(--patina)' }}
                    >
                      ${Math.round(totalSavings).toLocaleString()}/yr
                    </div>
                    <div className="font-mono text-[11px]" style={{ color: 'var(--ink-2)' }}>
                      {measures.length} ASHRAE II Measures
                    </div>
                  </div>
                  <div className="ww-subpanel rounded-2xl p-3">
                    <div className="font-mono text-[10px]" style={{ color: 'var(--ink-3)' }}>
                      BLENDED PAYBACK
                    </div>
                    <div
                      className="mt-1 font-mono text-base font-semibold tabular-nums"
                      style={{ color: 'var(--copper-ink)' }}
                    >
                      {blendedPayback > 0 ? `${blendedPayback.toFixed(1)} yrs` : 'Pending'}
                    </div>
                    <div className="font-mono text-[11px]" style={{ color: 'var(--ink-2)' }}>
                      CapEx ${Math.round(totalCapex).toLocaleString()}
                    </div>
                  </div>
                  <div className="ww-subpanel rounded-2xl p-3">
                    <div className="font-mono text-[10px]" style={{ color: 'var(--ink-3)' }}>
                      GHG REDUCTION
                    </div>
                    <div className="mt-1 font-mono text-base font-semibold tabular-nums">
                      -{totalGHG.toFixed(1)} MTCO2e
                    </div>
                    <div className="font-mono text-[11px]" style={{ color: 'var(--ink-2)' }}>
                      per year (LA EBEWE)
                    </div>
                  </div>
                </div>

                {/* Compact 4-Tab Phase II & Solar Inspector */}
                <div className="ww-perforated mt-4 pt-4">
                  <div className="flex flex-wrap gap-1.5">
                    {[
                      { key: 'equipment' as const, label: `Equipment (${equipment.length})` },
                      { key: 'water_rcx' as const, label: `Water & RCx (${waterFixtures.length + rcxFindings.length})` },
                      { key: 'ecms' as const, label: `ASHRAE ECMs (${measures.length})` },
                      { key: 'solar' as const, label: activeBuilding.solarAssessment ? `Solar (${activeBuilding.solarAssessment.systemCapacityKWdc.toFixed(1)} kW)` : 'Solar Roof' },
                    ].map((tab) => (
                      <button
                        key={tab.key}
                        type="button"
                        onClick={() => setPhaseIITab(tab.key)}
                        className="rounded-full border px-3 py-1 font-mono text-[11px] font-semibold transition"
                        style={
                          phaseIITab === tab.key
                            ? {
                                borderColor: 'var(--copper-ink)',
                                backgroundColor: 'var(--copper-soft)',
                                color: 'var(--copper-ink)',
                              }
                            : {
                                borderColor: 'var(--hairline-strong)',
                                backgroundColor: 'var(--surface-2)',
                                color: 'var(--ink-2)',
                              }
                        }
                      >
                        {tab.label}
                      </button>
                    ))}
                  </div>

                  <div className="mt-3 space-y-2 text-xs">
                    {phaseIITab === 'equipment' &&
                      (equipment.length === 0 ? (
                        <p style={{ color: 'var(--ink-2)' }}>No equipment plates synced yet.</p>
                      ) : (
                        equipment.map((eq) => (
                          <div key={eq.id} className="ww-subpanel flex flex-wrap items-center justify-between gap-2 rounded-xl px-3.5 py-2.5">
                            <div>
                              <span className="font-mono font-semibold">{eq.tagName}</span>
                              <span className="ml-2" style={{ color: 'var(--ink-2)' }}>
                                {eq.manufacturer} {eq.modelNumber} · {eq.capacityLabel}
                              </span>
                            </div>
                            <span className="font-mono text-[11px]" style={{ color: 'var(--patina)' }}>
                              {eq.roomOrZone}
                            </span>
                          </div>
                        ))
                      ))}

                    {phaseIITab === 'water_rcx' && (
                      <>
                        {waterFixtures.map((wf) => (
                          <div key={wf.id} className="ww-subpanel flex items-center justify-between gap-2 rounded-xl px-3.5 py-2.5">
                            <span>
                              <strong className="font-mono">{wf.quantity}x</strong> {wf.kind.replace(/_/g, ' ')} @ {wf.flowRateValue} {wf.flowRateUnit}
                            </span>
                            <span className="font-mono text-[11px]" style={{ color: 'var(--copper-ink)' }}>
                              {wf.roomOrZone}
                            </span>
                          </div>
                        ))}
                        {rcxFindings.map((r) => (
                          <div key={r.id} className="ww-subpanel rounded-xl px-3.5 py-2.5">
                            <div className="font-semibold" style={{ color: 'var(--brass)' }}>
                              RCx · {r.title}
                            </div>
                            <div className="mt-0.5 text-[11px]" style={{ color: 'var(--ink-2)' }}>
                              {r.roomOrZone} · {r.observation}
                            </div>
                          </div>
                        ))}
                      </>
                    )}

                    {phaseIITab === 'ecms' &&
                      measures.map((m) => (
                        <div key={m.id} className="ww-subpanel flex flex-wrap items-center justify-between gap-2 rounded-xl px-3.5 py-2.5">
                          <div>
                            <span className="font-mono font-semibold" style={{ color: 'var(--patina)' }}>
                              {m.code}
                            </span>
                            <span className="ml-2 font-medium">{m.title}</span>
                          </div>
                          <span className="font-mono text-[11px] font-semibold" style={{ color: 'var(--copper-ink)' }}>
                            ${Math.round(m.annualCostSavingsUSD).toLocaleString()}/yr · {m.simplePaybackYears.toFixed(1)} yr
                          </span>
                        </div>
                      ))}

                    {phaseIITab === 'solar' &&
                      (activeBuilding.solarAssessment ? (
                        <div className="ww-subpanel space-y-2 rounded-xl p-3.5">
                          <div className="flex flex-wrap items-center justify-between gap-2 font-mono text-[11px]">
                            <span style={{ color: 'var(--brass)' }}>{activeBuilding.solarAssessment.sourceLabel}</span>
                            <span style={{ color: 'var(--patina)' }}>
                              {activeBuilding.solarAssessment.maxPanelCount} Panels · {activeBuilding.solarAssessment.systemCapacityKWdc.toFixed(1)} kWdc
                            </span>
                          </div>
                          <div className="grid grid-cols-1 gap-2 font-mono text-[11px] sm:grid-cols-3">
                            <div>
                              <span style={{ color: 'var(--ink-3)' }}>ROOF: </span>
                              <strong>{activeBuilding.solarAssessment.roofGroundAreaSqFt.toLocaleString()} ft²</strong>
                            </div>
                            <div>
                              <span style={{ color: 'var(--ink-3)' }}>YIELD: </span>
                              <strong>{Math.round(activeBuilding.solarAssessment.annualEnergyAcKWh).toLocaleString()} kWh/yr</strong>
                            </div>
                            <div>
                              <span style={{ color: 'var(--ink-3)' }}>OFFSET: </span>
                              <strong>-{activeBuilding.solarAssessment.annualCarbonOffsetMTCO2e.toFixed(1)} MT/yr</strong>
                            </div>
                          </div>
                          <p className="text-[11px]" style={{ color: 'var(--ink-2)' }}>
                            {activeBuilding.solarAssessment.siteContextSummary}
                          </p>
                          {activeBuilding.solarAssessment.mapsPlaceURLs &&
                            activeBuilding.solarAssessment.mapsPlaceURLs.length > 0 && (
                              <div className="flex flex-wrap items-center gap-1.5 pt-1">
                                <span className="font-mono text-[10px]" style={{ color: 'var(--ink-3)' }}>
                                  SOURCES FROM GOOGLE MAPS:
                                </span>
                                {activeBuilding.solarAssessment.mapsPlaceURLs.map((rawUrl, i) => {
                                  if (!/^https?:\/\//i.test(rawUrl)) return null;
                                  const label =
                                    activeBuilding.solarAssessment?.mapsPlaceTitles?.[i] ??
                                    activeBuilding.address;
                                  return (
                                    <a
                                      key={rawUrl}
                                      href={rawUrl}
                                      target="_blank"
                                      rel="noreferrer"
                                      className="rounded-full px-2.5 py-0.5 font-mono text-[10px] font-semibold"
                                      style={{
                                        backgroundColor: 'var(--patina-soft)',
                                        color: 'var(--patina)',
                                      }}
                                    >
                                      {label} (Google Maps) ↗
                                    </a>
                                  );
                                })}
                              </div>
                            )}
                        </div>
                      ) : (
                        <p style={{ color: 'var(--ink-2)' }}>Run Screen Rooftop Solar in iOS Step 1 to sync satellite PV sizing.</p>
                      ))}
                  </div>
                </div>
              </div>
            );
          })()}

          {/* 5. Sovereign Hardware Privacy Audit Ledger */}
          <div
            className="ww-card ww-fade-up rounded-3xl p-6"
            style={{ borderColor: 'var(--hairline-strong)' }}
          >
            <div className="flex flex-wrap items-center justify-between gap-4">
              <div>
                <span
                  className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                  style={{ color: 'var(--ink-2)' }}
                >
                  ONLY_ON_DEVICE / CRYPTOGRAPHIC PRIVACY LEDGER
                </span>
                <h3 className="font-serif-display mt-1 text-xl font-medium">
                  Append-Only Tenant Privacy Receipts
                </h3>
              </div>
              <span className="ww-sovereign-seal font-mono text-[11px] font-semibold">
                0B RAW PII TO CLOUD
              </span>
            </div>

            <div className="mt-4 space-y-3">
              {buildingReceipts.length === 0 ? (
                <p className="text-xs" style={{ color: 'var(--ink-2)' }}>
                  No tenant PII receipts recorded yet.
                </p>
              ) : (
                buildingReceipts.map((r) => (
                  <div key={r.id} className="ww-subpanel rounded-2xl p-4">
                    <div className="flex flex-wrap items-center justify-between gap-4">
                      <span className="text-sm font-semibold">{r.documentLabel}</span>
                      <span
                        className="shrink-0 whitespace-nowrap rounded-full px-2.5 py-0.5 font-mono text-[11px] font-semibold"
                        style={{ backgroundColor: 'var(--enclave-soft)', color: 'var(--enclave)' }}
                      >
                        {r.bytesSentToCloud}B Raw PII
                      </span>
                    </div>
                    <p className="mt-2 text-xs leading-relaxed" style={{ color: 'var(--ink-2)' }}>
                      {r.redactedSummary}
                    </p>

                    <div className="mt-3.5 grid grid-cols-2 gap-2 sm:grid-cols-4">
                      {[
                        { label: 'Names', value: r.scrubbedNamesCount },
                        { label: 'Phones', value: r.scrubbedPhonesCount },
                        { label: 'Emails', value: r.scrubbedEmailsCount },
                        { label: 'Accts', value: r.scrubbedAccountDigitsCount },
                      ].map((stat) => (
                        <div
                          key={stat.label}
                          className="rounded-xl border px-2.5 py-2 text-center"
                          style={{
                            borderColor: 'var(--hairline)',
                            backgroundColor: 'var(--surface)',
                          }}
                        >
                          <div className="font-mono text-base font-semibold tabular-nums">
                            {stat.value}
                          </div>
                          <div
                            className="font-mono text-[11px] font-medium"
                            style={{ color: 'var(--ink-2)' }}
                          >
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

          {/* 6. Desktop ESPM Filing Desk & 3-Gate Launchpad */}
          <div className="ww-card ww-fade-up rounded-3xl p-6">
            <div className="flex flex-wrap items-center justify-between gap-4">
              <div>
                <span
                  className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                  style={{ color: 'var(--copper-ink)' }}
                >
                  EPA PORTFOLIO MANAGER + LADBS
                </span>
                <h3 className="font-serif-display mt-1 text-xl font-medium">
                  Desktop ESPM Filing Desk
                </h3>
              </div>
              <button
                type="button"
                onClick={() =>
                  downloadCSV(
                    `ESPM_Property_${activeBuilding.normalizedBuildingID}.csv`,
                    buildPropertyCSV(activeBuilding)
                  )
                }
                className="shrink-0 whitespace-nowrap rounded-full border px-4 py-2 font-mono text-[11px] font-semibold transition"
                style={{
                  borderColor: 'var(--hairline-strong)',
                  backgroundColor: 'var(--surface-2)',
                  color: 'var(--ink)',
                }}
              >
                Download CSV
              </button>
            </div>

            <div className="mt-4 space-y-2.5">
              {meterTSVs.length === 0 ? (
                <p className="text-xs" style={{ color: 'var(--ink-2)' }}>
                  No parsed meters synced yet. Import a utility bill PDF in Step 3 on iOS.
                </p>
              ) : (
                meterTSVs.map((m) => {
                  const summary = meterSummaries.get(m.title);
                  const isCopied = copiedKey === `tsv-${m.title}`;
                  return (
                    <div
                      key={m.title}
                      className="ww-subpanel flex flex-wrap items-center justify-between gap-4 rounded-2xl px-4 py-3.5"
                    >
                      <div className="min-w-0">
                        <div className="flex flex-wrap items-center gap-2">
                          <span className="font-mono text-xs font-semibold">{m.title}</span>
                          {summary && summary.multiplier > 1 && (
                            <span
                              className="rounded-md px-1.5 py-0.5 font-mono text-[11px] font-semibold"
                              style={{
                                backgroundColor: 'var(--silver-soft)',
                                color: 'var(--silver)',
                              }}
                            >
                              {summary.multiplier}x CT
                            </span>
                          )}
                        </div>
                        <div
                          className="mt-1 font-mono text-[11px] tabular-nums"
                          style={{ color: 'var(--ink-2)' }}
                        >
                          {m.rowCount} period(s)
                          {summary
                            ? ` · ${Math.round(summary.totalUsage).toLocaleString()} ${summary.unit} total`
                            : ''}
                        </div>
                      </div>
                      <button
                        type="button"
                        onClick={() => handleCopy(`tsv-${m.title}`, m.title, m.tsv)}
                        className="shrink-0 whitespace-nowrap rounded-full border px-4 py-1.5 font-mono text-[11px] font-semibold transition"
                        style={
                          isCopied
                            ? {
                                borderColor: 'var(--patina)',
                                backgroundColor: 'var(--patina-soft)',
                                color: 'var(--patina)',
                              }
                            : {
                                borderColor: 'var(--copper-ink)',
                                backgroundColor: 'var(--copper-soft)',
                                color: 'var(--copper-ink)',
                              }
                        }
                      >
                        {isCopied ? 'Copied TSV' : 'Copy TSV'}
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
                className="ww-subpanel group rounded-2xl p-4 transition hover:-translate-y-0.5"
              >
                <div className="flex items-center justify-between">
                  <span
                    className="font-mono text-[11px] font-semibold"
                    style={{ color: 'var(--ink-3)' }}
                  >
                    GATE 01
                  </span>
                  <span
                    className="h-2 w-2 rounded-full"
                    style={{
                      backgroundColor: activeBuilding.checklist.ladbsRegistrationFeePaid
                        ? 'var(--patina)'
                        : 'var(--brass)',
                    }}
                  />
                </div>
                <div className="mt-2 flex items-center justify-between text-sm font-semibold">
                  <span>LADBS EBEWE Portal</span>
                  <span aria-hidden="true" style={{ color: 'var(--copper-ink)' }}>
                    ↗
                  </span>
                </div>
                <div className="mt-0.5 font-mono text-[11px]" style={{ color: 'var(--ink-2)' }}>
                  $64.66 Fee · Due June 1
                </div>
              </a>

              <a
                href="https://portfoliomanager.energystar.gov/"
                target="_blank"
                rel="noreferrer"
                className="ww-subpanel group rounded-2xl p-4 transition hover:-translate-y-0.5"
              >
                <div className="flex items-center justify-between">
                  <span
                    className="font-mono text-[11px] font-semibold"
                    style={{ color: 'var(--ink-3)' }}
                  >
                    GATE 02
                  </span>
                  <span
                    className="h-2 w-2 rounded-full"
                    style={{
                      backgroundColor:
                        activeBuilding.checklist.espmWholeBuildingMetersAssociated &&
                        activeBuilding.checklist.espmDataQualityCheckerPassed
                          ? 'var(--patina)'
                          : 'var(--brass)',
                    }}
                  />
                </div>
                <div className="mt-2 flex items-center justify-between text-sm font-semibold">
                  <span>EPA Portfolio Manager</span>
                  <span aria-hidden="true" style={{ color: 'var(--copper-ink)' }}>
                    ↗
                  </span>
                </div>
                <div className="mt-0.5 font-mono text-[11px]" style={{ color: 'var(--ink-2)' }}>
                  Paste TSV + 12/31 DQC
                </div>
              </a>

              <a
                href={`https://dbs.lacity.gov/benchmarking${activeBuilding.reportingYear}`}
                target="_blank"
                rel="noreferrer"
                className="ww-subpanel group rounded-2xl p-4 transition hover:-translate-y-0.5"
              >
                <div className="flex items-center justify-between">
                  <span
                    className="font-mono text-[11px] font-semibold"
                    style={{ color: 'var(--ink-3)' }}
                  >
                    GATE 03
                  </span>
                  <span
                    className="h-2 w-2 rounded-full"
                    style={{
                      backgroundColor: activeBuilding.checklist.ladbsDataRequestTransmitted
                        ? 'var(--patina)'
                        : 'var(--brass)',
                    }}
                  />
                </div>
                <div className="mt-2 flex items-center justify-between text-sm font-semibold">
                  <span>LADBS Data Request</span>
                  <span aria-hidden="true" style={{ color: 'var(--copper-ink)' }}>
                    ↗
                  </span>
                </div>
                <div className="mt-0.5 font-mono text-[11px]" style={{ color: 'var(--ink-2)' }}>
                  Transmit RY {activeBuilding.reportingYear}
                </div>
              </a>
            </div>
          </div>
        </section>
      </main>

      {/* Governance, Architecture & Open-Source About Footer */}
      <footer
        id="governance-about"
        aria-label="Governance, Architecture and Open-Source About"
        className="mx-auto max-w-7xl px-6 pb-10"
      >
        <div
          className="ww-card ww-fade-up rounded-3xl p-6"
          style={{ borderColor: 'var(--hairline-strong)' }}
        >
          <div className="flex flex-wrap items-start justify-between gap-4">
            <div>
              <span
                className="font-mono text-[11px] font-semibold uppercase tracking-[0.14em]"
                style={{ color: 'var(--copper-ink)' }}
              >
                GOVERNANCE · ARCHITECTURE · OPEN SOURCE
              </span>
              <h2 className="font-serif-display mt-1 text-xl font-medium">
                Governance, Architecture &amp; Open-Source About
              </h2>
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <span className="ww-sovereign-seal font-mono text-[11px] font-semibold">
                GNU AGPL-3.0
              </span>
              <span
                className="rounded-full px-3 py-1 font-mono text-[11px] font-semibold"
                style={{ backgroundColor: 'var(--patina-soft)', color: 'var(--patina)' }}
              >
                35/35 XCTESTS · E2E VERIFIED
              </span>
            </div>
          </div>

          <div className="mt-5 grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
            <div className="ww-subpanel rounded-2xl p-4">
              <div className="flex items-center gap-2">
                <span
                  className="h-2 w-2 shrink-0 rounded-full"
                  style={{ backgroundColor: 'var(--patina)' }}
                />
                <span
                  className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                  style={{ color: 'var(--patina)' }}
                >
                  Security &amp; App Check
                </span>
              </div>
              <p className="mt-2 break-words text-xs leading-relaxed" style={{ color: 'var(--ink-2)' }}>
                <code className="font-mono text-[11px]" style={{ color: 'var(--ink)' }}>
                  ReCaptchaEnterpriseProvider
                </code>{' '}
                (Web) +{' '}
                <code className="font-mono text-[11px]" style={{ color: 'var(--ink)' }}>
                  AppAttest
                </code>{' '}
                (iOS) +{' '}
                <code className="font-mono text-[11px]" style={{ color: 'var(--ink)' }}>
                  useLimitedUseAppCheckTokens: true
                </code>{' '}
                + App-Check Gen 2 Solar Cloud Function (
                <code className="font-mono text-[11px]" style={{ color: 'var(--ink)' }}>
                  consume: true
                </code>
                ).
              </p>
            </div>

            <div className="ww-subpanel rounded-2xl p-4">
              <div className="flex items-center gap-2">
                <span
                  className="h-2 w-2 shrink-0 rounded-full"
                  style={{ backgroundColor: 'var(--silver)' }}
                />
                <span
                  className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                  style={{ color: 'var(--silver)' }}
                >
                  Hybrid AI Resilience
                </span>
              </div>
              <p className="mt-2 break-words text-xs leading-relaxed" style={{ color: 'var(--ink-2)' }}>
                Apple{' '}
                <code className="font-mono text-[11px]" style={{ color: 'var(--ink)' }}>
                  SystemLanguageModel.default
                </code>{' '}
                (iOS) + Chrome Gemini Nano (Web) + Remote Config (
                <code className="font-mono text-[11px]" style={{ color: 'var(--ink)' }}>
                  gemini-4-neon
                </code>{' '}
                with automatic free-tier{' '}
                <code className="font-mono text-[11px]" style={{ color: 'var(--ink)' }}>
                  gemini-4-hydrogen
                </code>{' '}
                fallback).
              </p>
            </div>

            <div className="ww-subpanel rounded-2xl p-4">
              <div className="flex items-center gap-2">
                <span
                  className="h-2 w-2 shrink-0 rounded-full"
                  style={{ backgroundColor: 'var(--enclave)' }}
                />
                <span
                  className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                  style={{ color: 'var(--enclave)' }}
                >
                  Strict Privacy Boundary
                </span>
              </div>
              <p className="mt-2 break-words text-xs leading-relaxed" style={{ color: 'var(--ink-2)' }}>
                <code className="font-mono text-[11px]" style={{ color: 'var(--ink)' }}>
                  ONLY_ON_DEVICE
                </code>{' '}
                <code className="font-mono text-[11px]" style={{ color: 'var(--ink)' }}>
                  PrivacyRedactor.swift
                </code>{' '}
                (0B Raw PII to Cloud, zero Firebase imports), backed by append-only Firestore{' '}
                <code className="font-mono text-[11px]" style={{ color: 'var(--ink)' }}>
                  privacyReceipts
                </code>{' '}
                rules.
              </p>
            </div>

            <div className="ww-subpanel rounded-2xl p-4">
              <div className="flex items-center gap-2">
                <span
                  className="h-2 w-2 shrink-0 rounded-full"
                  style={{ backgroundColor: 'var(--copper-ink)' }}
                />
                <span
                  className="font-mono text-[11px] font-semibold uppercase tracking-wider"
                  style={{ color: 'var(--copper-ink)' }}
                >
                  Verification &amp; Open Source
                </span>
              </div>
              <p className="mt-2 break-words text-xs leading-relaxed" style={{ color: 'var(--ink-2)' }}>
                <span className="font-mono font-semibold" style={{ color: 'var(--ink)' }}>
                  35/35
                </span>{' '}
                XCTests + Physical iPhone E2E. Prior Wattwalk product specs disclosed (zero imported
                code); iOS 27 hybrid app, Gen 2 function, and Chrome /judge built Nov 11-30, 2026
                (implemented Nov 27-30).
              </p>
            </div>
          </div>

          <div className="ww-perforated mt-5 flex flex-wrap items-center justify-between gap-3 pt-4">
            <div className="flex flex-wrap items-center gap-2 font-mono text-[11px] font-semibold">
              <a
                href="https://github.com/mrbese/wattwalk-hybrid"
                target="_blank"
                rel="noreferrer"
                className="inline-flex items-center gap-1.5 rounded-full border px-3 py-1 transition hover:-translate-y-0.5"
                style={{
                  borderColor: 'var(--hairline-strong)',
                  backgroundColor: 'var(--surface-2)',
                  color: 'var(--ink)',
                }}
              >
                <span>Public GitHub</span>
                <span aria-hidden="true" style={{ color: 'var(--copper-ink)' }}>
                  ↗
                </span>
              </a>
              <a
                href="https://testflight.apple.com/join/gKQfgFSs"
                target="_blank"
                rel="noreferrer"
                className="inline-flex items-center gap-1.5 rounded-full border px-3 py-1 transition hover:-translate-y-0.5"
                style={{
                  borderColor: 'var(--hairline-strong)',
                  backgroundColor: 'var(--surface-2)',
                  color: 'var(--ink)',
                }}
              >
                <span>TestFlight (iOS)</span>
                <span aria-hidden="true" style={{ color: 'var(--copper-ink)' }}>
                  ↗
                </span>
              </a>
              <a
                href="https://wattwalk-judge.web.app"
                target="_blank"
                rel="noreferrer"
                className="inline-flex items-center gap-1.5 rounded-full border px-3 py-1 transition hover:-translate-y-0.5"
                style={{
                  borderColor: 'var(--hairline-strong)',
                  backgroundColor: 'var(--surface-2)',
                  color: 'var(--ink)',
                }}
              >
                <span>Firebase Mirror</span>
                <span aria-hidden="true" style={{ color: 'var(--copper-ink)' }}>
                  ↗
                </span>
              </a>
              <a
                href="https://github.com/mrbese/wattwalk-hybrid/blob/main/LICENSE"
                target="_blank"
                rel="noreferrer"
                className="inline-flex items-center gap-1.5 rounded-full border px-3 py-1 transition hover:-translate-y-0.5"
                style={{
                  borderColor: 'var(--copper-ink)',
                  backgroundColor: 'var(--copper-soft)',
                  color: 'var(--copper-ink)',
                }}
              >
                <span>LICENSE</span>
                <span aria-hidden="true">↗</span>
              </a>
            </div>

            <div className="font-mono text-[11px] font-semibold" style={{ color: 'var(--ink-2)' }}>
              GNU AGPL-3.0 (LICENSE) · Copyright 2026 Omer Bese
            </div>
          </div>
        </div>
      </footer>
    </div>
  );
}
