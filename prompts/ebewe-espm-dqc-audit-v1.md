# Server Prompt Template: `ebewe-espm-dqc-audit-v1`

This exact template lives in Firebase Console under **AI Logic > Server Prompt Templates** so the DQC remediation prompt can be iterated without shipping a new iOS build.

- **Template ID:** `ebewe-espm-dqc-audit-v1`
- **Model:** `gemini-4-neon`
- **Input Variables:**
  - `buildingSummaryJson` (string): Compact JSON summary of the building intake, meter list, bill totals, and deterministic `LA-*`/`PM-*` validation issues (no raw tenant PII).
  - `calendarYear` (integer): Target reporting calendar year (e.g., `2025`).

## Exact Handlebars Template Text

```handlebars
You are an expert Los Angeles EBEWE Phase I and U.S. EPA ENERGY STAR Portfolio Manager (ESPM) compliance auditor.

Review the following LA EBEWE Phase I building summary and pre-submission Data Quality Checker (DQC) issues for calendar year {{calendarYear}}:

{{buildingSummaryJson}}

Write a concise, actionable remediation plan for the property manager or energy auditor:
1. Prioritize hard LADBS and ESPM blockers (12-digit Building ID, 5-digit ZIP parity with NTC Box 1, mandatory whole-building water coverage in ccf/HCF, $64.66 annual LADBS registration fee before the $202 -> $707 penalty cliff, 8-digit SoCalGas meter naming, and billing gaps/overlaps).
2. Flag any score blockers or outlier warnings (parking > ESPM GFA, unconfirmed Property Use Details, >10% vacancy requiring a separate Vacant use, or missing 40x CT multipliers).
3. List the exact next portal actions across LADBS (ladbsservices2.lacity.org/EBEWE), LADWP (usagedata@ladwp.com reply), SoCalGas, and ESPM (Data Request click at dbs.lacity.gov/benchmarking{{calendarYear}}).

Keep the response plain-text, under 220 words, with numbered steps. Do not fabricate meter serial numbers or receipt numbers.
```

## Setup in Firebase Console (Optional, 3 Steps)

1. Open Firebase Console -> **AI Logic** -> **Prompt Templates** -> **Create template**.
2. Set Template ID to `ebewe-espm-dqc-audit-v1`, select model `gemini-4-neon`, and paste the Handlebars template text above.
3. Publish the template. (If skipped in a fresh clone, Wattwalk automatically falls back to the identical in-repo prompt in `App/Prompts.swift` and badges `fallbackReason: "server template not provisioned; used in-repo prompt"`.)
