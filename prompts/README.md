# Wattwalk Server Prompt Templates

Stores the Firebase AI Logic Server Prompt Template used for LA EBEWE Data Quality Checker (DQC) remediation so compliance wording and portal steps can be updated from Firebase Console without shipping a new iOS build.

## Included template

- **File:** [`ebewe-espm-dqc-audit-v1.md`](ebewe-espm-dqc-audit-v1.md)
- **Template ID:** `ebewe-espm-dqc-audit-v1` (read from Remote Config key `dqc_server_template_id`)
- **Inputs:** `buildingSummaryJson` (non-PII JSON summary of intake, meters, bills, and `LA-*`/`PM-*` issues) and `calendarYear` (integer reporting year)

## Console provisioning (optional)

1. Open Firebase Console -> **AI Logic** -> **Prompt Templates** -> **Create template**.
2. Set Template ID to `ebewe-espm-dqc-audit-v1`, choose `gemini-4-neon` (or free-tier `gemini-4-hydrogen` if billing is not active), paste the Handlebars block from [`ebewe-espm-dqc-audit-v1.md`](ebewe-espm-dqc-audit-v1.md), and publish.

## Automatic fallback and free-tier compatibility

- **Zero-config fallback:** If the template is not provisioned in a fresh clone, [`App/CloudComplianceService.swift#L521`](../App/CloudComplianceService.swift#L521) catches the missing template and falls back automatically to [`#L554`](../App/CloudComplianceService.swift#L554) using the identical in-repo prompt at [`App/Prompts.swift#L100`](../App/Prompts.swift#L100).
- **Free-tier resilience:** Both the server template (when set to `gemini-4-hydrogen`) and the in-repo fallback (via `withModelFallback` to `gemini-4-hydrogen`) operate without Cloud Billing enabled.
