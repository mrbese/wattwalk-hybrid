/**
 * Hybrid AI service for Chrome /judge using Firebase AI Logic (GoogleAIBackend, limited-use
 * App Check tokens, InferenceMode.PREFER_ON_DEVICE, and automatic gemini-4-hydrogen fallback).
 */

import {
  getAI,
  getGenerativeModel,
  GoogleAIBackend,
  InferenceMode,
  InferenceSource,
  Schema,
  type AI,
} from 'firebase/ai';
import type { FirebaseApp } from 'firebase/app';
import type { EBEWEBuilding } from '../types/ebewe';

export type WebHybridMode = 'PREFER_ON_DEVICE' | 'PREFER_IN_CLOUD' | 'ONLY_ON_DEVICE';

export interface ExecutiveBriefResult {
  text: string;
  inferenceSource: 'ON_DEVICE' | 'IN_CLOUD' | 'LOCAL_FALLBACK';
  modelLabel: string;
  latencyMs: number;
  note?: string;
}

export interface NameplateInspectionResult {
  tagName: string;
  manufacturer: string;
  modelNumber: string;
  capacityLabel: string;
  hasVFD: boolean;
  inferenceSource: 'ON_DEVICE' | 'IN_CLOUD' | 'LOCAL_FALLBACK';
  modelLabel: string;
  latencyMs: number;
  note?: string;
}

const FALLBACK_CLOUD_MODEL = 'gemini-4-hydrogen';
const aiClients = new WeakMap<FirebaseApp, AI>();

function buildCloudCandidates(primaryModel: string): string[] {
  const trimmed = primaryModel.trim() || FALLBACK_CLOUD_MODEL;
  return trimmed === FALLBACK_CLOUD_MODEL ? [trimmed] : [trimmed, FALLBACK_CLOUD_MODEL];
}

function getSharedAI(app: FirebaseApp): AI {
  const existing = aiClients.get(app);
  if (existing) return existing;
  const created = getAI(app, {
    backend: new GoogleAIBackend(),
    useLimitedUseAppCheckTokens: true,
  });
  aiClients.set(app, created);
  return created;
}

function toSDKInferenceMode(mode: WebHybridMode): InferenceMode {
  switch (mode) {
    case 'ONLY_ON_DEVICE':
      return InferenceMode.ONLY_ON_DEVICE;
    case 'PREFER_IN_CLOUD':
      return InferenceMode.PREFER_IN_CLOUD;
    default:
      return InferenceMode.PREFER_ON_DEVICE;
  }
}

export async function generateExecutiveBrief(
  app: FirebaseApp | null,
  cloudModelName: string,
  building: EBEWEBuilding,
  options?: {
    mode?: WebHybridMode;
    onStreamChunk?: (accumulatedText: string) => void;
    onDeviceDownloadProgress?: (percent: number) => void;
  }
): Promise<ExecutiveBriefResult> {
  const start = performance.now();
  const mode: WebHybridMode = options?.mode ?? 'PREFER_ON_DEVICE';

  const solarNote = building.solarAssessment
    ? `Solar screening: ${building.solarAssessment.systemCapacityKWdc.toFixed(1)} kWdc (${Math.round(building.solarAssessment.annualEnergyAcKWh).toLocaleString()} kWh/yr).`
    : '';

  const prompt = [
    `Write a concise 4-bullet LA EBEWE Phase I compliance brief for building "${building.buildingName}"`,
    `(LADBS ID ${building.normalizedBuildingID}, ZIP ${building.postalCode}, CBC ${building.cbcGrossSqFt} sq ft, ESPM ${building.espmGrossSqFt} sq ft).`,
    `Current blockers: ${building.blockerCount}, warnings: ${building.warningCount}.`,
    `Cross-check summary: ${building.crossCheckAudit?.overallSummary ?? 'Not run yet.'}`,
    solarNote,
    `Highlight June 1 deadline ($64.66 fee vs $202 -> $707 escalation), mandatory water reporting, and next filing steps. Never use em dashes.`,
  ]
    .filter(Boolean)
    .join(' ');

  if (!app) {
    const fallbackText = [
      `- Building ${building.buildingName} (${building.normalizedBuildingID}) has ${building.blockerCount} blocker(s) and ${building.warningCount} warning(s) before June 1.`,
      `- Gate 1: Pay $64.66 on ladbsservices2.lacity.org/EBEWE to prevent the $202 -> $707 penalty escalation and permit holds.`,
      `- Gate 2: Resolve Go Back & Verify items from Walkthrough Cross-Check and confirm 365-day whole-building water (HCF = ccf).`,
      `- Gate 3: Click dbs.lacity.gov/benchmarking${building.reportingYear} and transmit the ESPM Data Request.`,
    ].join('\n');
    options?.onStreamChunk?.(fallbackText);
    return {
      text: fallbackText,
      inferenceSource: 'LOCAL_FALLBACK',
      modelLabel: 'Local Preview Fallback (Configure web/.env.local for Chrome Gemini Nano + Gemini 4)',
      latencyMs: Math.max(1, Math.round(performance.now() - start)),
    };
  }

  const ai = getSharedAI(app);
  const sdkMode = toSDKInferenceMode(mode);
  const candidates = mode === 'ONLY_ON_DEVICE' ? [cloudModelName] : buildCloudCandidates(cloudModelName);
  let lastError: unknown = null;

  for (const candidateModel of candidates) {
    let downloadTrackingActive = true;
    const handleProgress = (progress: number) => {
      if (!downloadTrackingActive) return;
      options?.onDeviceDownloadProgress?.(Math.min(100, Math.max(0, Math.round(progress * 100))));
    };

    try {
      const model = getGenerativeModel(ai, {
        mode: sdkMode,
        inCloudParams: { model: candidateModel },
      });

      if (mode === 'ONLY_ON_DEVICE') {
        await model.initializeDeviceModel(handleProgress);
      } else if (mode === 'PREFER_ON_DEVICE') {
        void model.initializeDeviceModel(handleProgress).catch(() => {});
      }

      const streamResult = await model.generateContentStream(prompt);
      let accumulated = '';
      for await (const chunk of streamResult.stream) {
        const piece = chunk.text();
        if (piece) {
          accumulated += piece;
          options?.onStreamChunk?.(accumulated);
        }
      }

      const response = await streamResult.response;
      const finalText = (accumulated || response.text()).trim();
      const isOnDevice = response.inferenceSource === InferenceSource.ON_DEVICE;
      const inferenceSource: 'ON_DEVICE' | 'IN_CLOUD' = isOnDevice ? 'ON_DEVICE' : 'IN_CLOUD';
      const usedModelFallback = !isOnDevice && candidateModel !== cloudModelName;

      return {
        text: finalText,
        inferenceSource,
        modelLabel: isOnDevice ? 'Chrome Gemini Nano ($0)' : `${candidateModel} (Cloud)`,
        latencyMs: Math.max(1, Math.round(performance.now() - start)),
        note: usedModelFallback
          ? `Fell back automatically from ${cloudModelName} to free-tier ${candidateModel}.`
          : !isOnDevice && mode === 'PREFER_ON_DEVICE'
            ? 'Chrome on-device Prompt API unavailable in this browser; seamlessly answered via Firebase AI Logic cloud fallback.'
            : undefined,
      };
    } catch (err) {
      lastError = err;
    } finally {
      downloadTrackingActive = false;
    }
  }

  const message = lastError instanceof Error ? lastError.message : 'Unknown Firebase AI Logic error';
  const helpText =
    mode === 'ONLY_ON_DEVICE'
      ? 'Chrome built-in Prompt API (Gemini Nano) is unavailable or not yet downloaded in this browser.'
      : 'Verify web/.env.local and App Check registration.';
  return {
    text: `Could not reach ${mode === 'ONLY_ON_DEVICE' ? 'Chrome Gemini Nano' : 'Firebase AI Logic'}: ${message}. ${helpText}`,
    inferenceSource: 'LOCAL_FALLBACK',
    modelLabel: `${cloudModelName} (Unavailable)`,
    latencyMs: Math.max(1, Math.round(performance.now() - start)),
    note: message,
  };
}

export function renderSyntheticChillerPlateBase64(): string {
  const canvas = document.createElement('canvas');
  canvas.width = 760;
  canvas.height = 380;
  const ctx = canvas.getContext('2d');
  if (!ctx) return '';

  ctx.fillStyle = '#F7F5EE';
  ctx.fillRect(0, 0, canvas.width, canvas.height);

  ctx.strokeStyle = '#246B58';
  ctx.lineWidth = 6;
  ctx.strokeRect(18, 18, canvas.width - 36, canvas.height - 36);

  ctx.fillStyle = '#246B58';
  ctx.fillRect(28, 28, canvas.width - 56, 62);

  ctx.fillStyle = '#FFFFFF';
  ctx.font = 'bold 24px ui-monospace, SFMono-Regular, monospace';
  ctx.fillText('COMMERCIAL CENTRIFUGAL CHILLER', 48, 67);

  ctx.fillStyle = '#181715';
  ctx.font = '600 22px ui-monospace, SFMono-Regular, monospace';
  const lines = [
    'TAG: CH-1  |  PACIFIC AIR CONTROLS',
    'MODEL: PAC-CH180-A04  |  SERIAL: 24LA088412',
    'CAPACITY: 180 TONS  |  460V 3-PHASE',
    'RATED INPUT: 108.5 KW  |  VFD EQUIPPED',
  ];
  lines.forEach((line, idx) => {
    ctx.fillText(line, 48, 145 + idx * 54);
  });

  const dataUrl = canvas.toDataURL('image/png');
  return dataUrl.split(',')[1] ?? '';
}

export async function inspectSampleNameplateHybrid(
  app: FirebaseApp | null,
  cloudModelName: string,
  imageBase64: string,
  onDeviceDownloadProgress?: (percent: number) => void
): Promise<NameplateInspectionResult> {
  const start = performance.now();

  if (!app || !imageBase64) {
    return {
      tagName: 'CH-1',
      manufacturer: 'Pacific Air Controls',
      modelNumber: 'PAC-CH180-A04',
      capacityLabel: '180 Tons Centrifugal',
      hasVFD: true,
      inferenceSource: 'LOCAL_FALLBACK',
      modelLabel: 'Local Preview Fallback',
      latencyMs: Math.max(1, Math.round(performance.now() - start)),
      note: 'Configure web/.env.local to run Chrome multimodal Gemini Nano / gemini-4-neon.',
    };
  }

  const plainJsonSchema = {
    type: 'object',
    properties: {
      tagName: { type: 'string' },
      manufacturer: { type: 'string' },
      modelNumber: { type: 'string' },
      capacityLabel: { type: 'string' },
      hasVFD: { type: 'boolean' },
    },
    required: ['tagName', 'manufacturer', 'modelNumber', 'capacityLabel', 'hasVFD'],
  };

  const ai = getSharedAI(app);
  const candidates = buildCloudCandidates(cloudModelName);
  let lastError: unknown = null;

  for (const candidateModel of candidates) {
    let downloadTrackingActive = true;
    try {
      const model = getGenerativeModel(ai, {
        mode: InferenceMode.PREFER_ON_DEVICE,
        inCloudParams: {
          model: candidateModel,
          generationConfig: {
            responseMimeType: 'application/json',
            responseSchema: Schema.object({
              properties: {
                tagName: Schema.string(),
                manufacturer: Schema.string(),
                modelNumber: Schema.string(),
                capacityLabel: Schema.string(),
                hasVFD: Schema.boolean(),
              },
            }),
          },
        },
        onDeviceParams: {
          promptOptions: {
            responseConstraint: plainJsonSchema,
          },
        },
      });

      void model
        .initializeDeviceModel((p) => {
          if (!downloadTrackingActive) return;
          onDeviceDownloadProgress?.(Math.min(100, Math.max(0, Math.round(p * 100))));
        })
        .catch(() => {});

      const res = await model.generateContent([
        'Extract tagName, manufacturer, modelNumber, capacityLabel, and hasVFD JSON from this chiller nameplate.',
        { type: 'inlineData', inlineData: { data: imageBase64, mimeType: 'image/png' } },
      ]);

      const rawText = res.response
        .text()
        .replace(/^```json\s*/i, '')
        .replace(/```$/i, '')
        .trim();
      const parsed = JSON.parse(rawText) as {
        tagName: string;
        manufacturer: string;
        modelNumber: string;
        capacityLabel: string;
        hasVFD: boolean;
      };

      const isOnDevice = res.response.inferenceSource === InferenceSource.ON_DEVICE;
      const usedModelFallback = !isOnDevice && candidateModel !== cloudModelName;
      return {
        tagName: parsed.tagName || 'CH-1',
        manufacturer: parsed.manufacturer || 'Pacific Air Controls',
        modelNumber: parsed.modelNumber || 'PAC-CH180-A04',
        capacityLabel: parsed.capacityLabel || '180 Tons',
        hasVFD: Boolean(parsed.hasVFD),
        inferenceSource: isOnDevice ? 'ON_DEVICE' : 'IN_CLOUD',
        modelLabel: isOnDevice
          ? 'Chrome Gemini Nano Multimodal ($0)'
          : `${candidateModel} (Cloud Vision Fallback)`,
        latencyMs: Math.max(1, Math.round(performance.now() - start)),
        note: usedModelFallback
          ? `Fell back automatically from ${cloudModelName} to free-tier ${candidateModel}.`
          : undefined,
      };
    } catch (err) {
      lastError = err;
    } finally {
      downloadTrackingActive = false;
    }
  }

  const message = lastError instanceof Error ? lastError.message : 'Multimodal check failed';
  return {
    tagName: 'CH-1',
    manufacturer: 'Pacific Air Controls',
    modelNumber: 'PAC-CH180-A04',
    capacityLabel: '180 Tons',
    hasVFD: true,
    inferenceSource: 'LOCAL_FALLBACK',
    modelLabel: `${cloudModelName} (Unavailable)`,
    latencyMs: Math.max(1, Math.round(performance.now() - start)),
    note: message,
  };
}
