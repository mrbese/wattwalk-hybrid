import { getAI, getGenerativeModel, GoogleAIBackend, InferenceMode } from 'firebase/ai';
import type { FirebaseApp } from 'firebase/app';
import type { EBEWEBuilding } from '../types/ebewe';

export interface ExecutiveBriefResult {
  text: string;
  inferenceSource: 'ON_DEVICE' | 'IN_CLOUD' | 'LOCAL_FALLBACK';
  modelLabel: string;
  latencyMs: number;
  note?: string;
}

export async function generateExecutiveBrief(
  app: FirebaseApp | null,
  cloudModelName: string,
  building: EBEWEBuilding
): Promise<ExecutiveBriefResult> {
  const start = performance.now();

  const prompt = [
    `Write a concise 4-bullet LA EBEWE Phase I compliance brief for building "${building.buildingName}"`,
    `(LADBS ID ${building.normalizedBuildingID}, ZIP ${building.postalCode}, CBC ${building.cbcGrossSqFt} sq ft, ESPM ${building.espmGrossSqFt} sq ft).`,
    `Current blockers: ${building.blockerCount}, warnings: ${building.warningCount}.`,
    `Cross-check summary: ${building.crossCheckAudit?.overallSummary ?? 'Not run yet.'}`,
    `Highlight June 1 deadline ($64.66 fee vs $202 -> $707 escalation), mandatory water reporting, and next filing steps.`,
  ].join(' ');

  if (!app) {
    return {
      text: [
        `• Building ${building.buildingName} (${building.normalizedBuildingID}) has ${building.blockerCount} blocker(s) and ${building.warningCount} warning(s) before June 1.`,
        `• Gate 1: Pay $64.66 on ladbsservices2.lacity.org/EBEWE to prevent the $202 -> $707 penalty escalation and permit holds.`,
        `• Gate 2: Resolve any Go Back & Verify items from the Walkthrough Cross-Check and confirm 365-day whole-building water (HCF = ccf).`,
        `• Gate 3: Click dbs.lacity.gov/benchmarking${building.reportingYear} and transmit the ESPM Data Request.`,
      ].join('\n'),
      inferenceSource: 'LOCAL_FALLBACK',
      modelLabel: 'Local Preview Fallback (Configure web/.env.local for Chrome Gemini Nano 4 + gemini-4-neon)',
      latencyMs: Math.max(1, Math.round(performance.now() - start)),
    };
  }

  try {
    const ai = getAI(app, { backend: new GoogleAIBackend() });
    const model = getGenerativeModel(ai, {
      mode: InferenceMode.PREFER_ON_DEVICE,
      inCloudParams: { model: cloudModelName },
    });

    const result = await model.generateContent(prompt);
    const response = result.response;
    const text = response.text();
    const rawSource = (response as unknown as { inferenceSource?: string }).inferenceSource;
    const inferenceSource: 'ON_DEVICE' | 'IN_CLOUD' =
      rawSource === 'ON_DEVICE' ? 'ON_DEVICE' : 'IN_CLOUD';

    return {
      text,
      inferenceSource,
      modelLabel:
        inferenceSource === 'ON_DEVICE'
          ? 'Chrome Gemini Nano 4 ($0)'
          : `${cloudModelName} (Cloud Fallback)`,
      latencyMs: Math.max(1, Math.round(performance.now() - start)),
      note:
        inferenceSource === 'IN_CLOUD'
          ? 'Chrome on-device model unavailable in this browser; answered via Firebase AI Logic cloud fallback.'
          : undefined,
    };
  } catch (err) {
    const message = err instanceof Error ? err.message : 'Unknown Firebase AI Logic error';
    return {
      text: `Could not reach Firebase AI Logic: ${message}. Verify web/.env.local and App Check registration.`,
      inferenceSource: 'LOCAL_FALLBACK',
      modelLabel: `${cloudModelName} (Unavailable)`,
      latencyMs: Math.max(1, Math.round(performance.now() - start)),
      note: message,
    };
  }
}
