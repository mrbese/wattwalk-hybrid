# LA EBEWE Phase I Annual Benchmarking: Technical and Regulatory Specification

Structured reference distilled from the LA EBEWE Phase I Automation research paper for the Wattwalk #BuildHybridAI 2026 implementation. Formatted with plain ASCII punctuation (no em dashes) per repository rules.

## 1. Executive Summary and Core System Boundaries

Automating City of Los Angeles Existing Buildings Energy and Water Efficiency (EBEWE) Phase I annual benchmarking coordinates four external systems around a fixed **June 1** annual deadline covering the prior calendar year (**January 1 through December 31**):

1. **LADBS EBEWE Portal** (`ladbsservices2.lacity.org/ebewe`): annual building registration and disclosure fee payment.
2. **U.S. EPA ENERGY STAR Portfolio Manager (ESPM)** (`portfoliomanager.energystar.gov`, Web Services REST/XML v27.0): property setup, meter consumption, Data Quality Checker (DQC), and municipal Data Request response.
3. **LADWP Whole-Building Benchmarking** (`ladwp.com/construction-services/building-benchmarking`): electricity (kWh) and mandatory potable water (HCF/ccf).
4. **SoCalGas Automated Benchmarking** (`eebenchmarking.socalgas.com/ab802/`): natural gas (therms) when a gas meter exists.

Key architectural and regulatory realities:

- **Zero PE license required:** Neither Phase I annual benchmarking nor any Phase I exemption or time extension requires a Professional Engineer (PE) or Registered Architect stamp.
- **Two mandatory human UI checkpoints:** Even with full ESPM Web Services v27.0 Data Response API automation (`POST .../send`), the building owner or agent must still (a) register and pay the annual LADBS disclosure fee (`$64.66`, comprising the `$61.00` base fee plus LADBS's `6%` Systems Development Surcharge) on the LADBS portal, and (b) click LADBS's annual Data Request URL (`dbs.lacity.gov/benchmarkingYYYY`) once in a browser to instantiate `dataRequestId`.
- **California AB 802 overlap (2026 rule change):** Starting in 2026, the California Energy Commission (CEC) no longer accepts direct statewide AB 802 energy reports for buildings inside Los Angeles City limits because EBEWE is an approved exempt local program under 20 CCR 1684. A compliant LA EBEWE filing automatically satisfies AB 802, provided it includes **mandatory whole-building water** and exact Building ID + ZIP parity with the Notice to Comply (NTC).
- **LADWP 4-to-6-week lead time:** Multi-tenant LADWP aggregation halts indefinitely until the applicant replies to `usagedata@ladwp.com` confirming every physical meter (including subterranean parking meters), creating an operational March 1 onboarding target ahead of June 1.

---

## 2. LADBS Scope, Legal Thresholds, Fees, Penalties, and Exemptions

### 2.1 Covered Buildings (LAMC Chapter IX, Article 1, Division 97, Sections 91.9701-91.9712)

| Ownership Classification | Minimum Gross Floor Area (CBC GFA) | Covered Building Types | Governing Code |
| --- | --- | --- | --- |
| Privately Owned | `>= 20,000 sq. ft.` | Commercial, multifamily residential, industrial/warehouse, mixed-use, condominiums (HOA), hotels, standalone parking garages | LAMC 91.9703, 91.9708.1 |
| Local State Agency | `>= 20,000 sq. ft.` | Local agency of the State of California (e.g., school districts) | LAMC 91.9703, 91.9708.1 |
| City of Los Angeles | `>= 7,500 sq. ft.` | Municipal buildings owned by the City of Los Angeles | LAMC 91.9703, 91.9708.1 |

- **CBC GFA vs. ESPM GFA:** LADBS determines the `20,000 sq. ft.` threshold using the California Building Code (CBC) Gross Floor Area (which includes parking), whereas ESPM Property GFA excludes parking garages. A standalone parking garage `>= 20,000 sq. ft.` CBC GFA must file under its own 12-digit LADBS Building ID.
- **5-Year Record Retention (LAMC 91.9707):** Owners must retain all utility bills, tenant/utility consent forms, and filing receipts for **5 years**.

### 2.2 Exact Fee and Non-Compliance Penalty Math

- **Annual Registration Fee (LAMC 91.9710):** `$61.00` base fee + `6%` Systems Development Surcharge = **`$64.66`** per building (quote `~$65` in UI; credit card adds `2.49%` online non-refundable service fee; e-check has `$0` service fee).
- **Non-Compliance Fine Escalation (LAMC 91.9709, 91.9712, 98.0411):**
  - *Note:* It is **not** `$202/day`. Missing June 1 and failing to cure an Order to Comply triggers a **flat `$202.00`** non-compliance invoice per building.
  - **After 30 days unpaid:** Adds a combined `250%` surcharge (`200%` late charge of `$404.00` + `50%` collection fee of `$101.00`), jumping the balance to **`$707.00`** with collection agency referral.
  - **After 60 days unpaid:** Interest accrues at `12%` per year (`1%` per month compounded monthly), reaching `$780.97` after 12 unpaid months (`$707.00 * 1.01^10`).
  - **Enforcement consequences:** Paying the fine **does not** mark the building compliant. The building stays `"NOT COMPLIED"` on LADBS Open Data and exposes the owner to withheld LADBS building permits, licenses, property violations/liens, and City Attorney referral until registered and filed. High EUI or a low ENERGY STAR score carries **zero** penalty under Phase I.

### 2.3 Non-PE Administrative Exemptions vs. Time Extensions

**Critical Misconception Guardrail:** Low physical occupancy (`< 50%`) or even `100%` vacancy alone **does NOT exempt** a building from LA EBEWE Phase I benchmarking (`EBEWE-Benchmark-FAQs-FINAL.pdf`). Financial distress or utility delay qualifies for a **Time Extension**, not an exemption.

| Pathway | Basis | Exact Eligibility Criteria | Required Proof | Submission Channel |
| --- | --- | --- | --- | --- |
| No CofO (New Construction) | LAMC 91.9705.3 | Lacked CofO or Temporary CofO for the entire benchmark calendar year | Copy of CofO / TCO issued after Jan 1 of benchmark year | Email `ladbs.ebewe@lacity.org` (`Exempt - [Building ID] - [Address]`) |
| Full-Year Renovation | LAMC 91.9705.3 | Entire building unoccupied due to renovation for the entire calendar year | Issued LADBS renovation permit + proof of full-year unoccupancy | Email `ladbs.ebewe@lacity.org` |
| Demolition Commenced | LAMC 91.9705.3 | Whole-building demolition permit issued and work commenced on or before June 1 | Issued demolition permit + confirmation work commenced | Email `ladbs.ebewe@lacity.org` |
| Zero Utility Service | LAMC 91.9705.3 | Received no energy or water services for the entire calendar year | Utility disconnect letters or zero-service bills for full year | Email `ladbs.ebewe@lacity.org` |
| Off the Grid | LADBS FAQ #14 | Connected to zero utility meters across all jurisdictions (including Beverly Hills / West Hollywood) | Documentation confirming zero utility meter connections | Email `ladbs.ebewe@lacity.org` |
| Sound Stage / Production | LAMC 91.9703 | Leased and used as sound stage, movie production, or post-production facility | Executed lease agreement; submit annually by **May 2** (30 days before June 1) | Email `ladbs.ebewe@lacity.org` |
| HCAI / OSHPD Healthcare | LAMC 91.9703 | State-regulated hospital/healthcare facility under HCAI jurisdiction | Building ID, Address, HCAI Facility Name, License #, `BLD-XXXXX` | Email `ladbs.ebewe@lacity.org` (`HCAI Exemption Request - LADBS Building ID: ...`) |
| Declared Disaster Tag | LADBS Policy | Tagged Red or Yellow by LADBS (or destroyed/severely damaged) in declared disaster | Building ID, tag color, photos/inspection records | Email `ladbs.ebewe@lacity.org` (`YYYY Disaster Exemption Request - Building ID: ...`) |
| Size `< 20,000 sq. ft.` / Scope | LAMC 91.9703 | Private building `< 20,000 sq. ft.` CBC GFA, residential hotel, or federal lease | CofO, County Assessor record, or Architect/Engineer GFA appraisal | Email `ladbs.ebewe@lacity.org` |
| Time Extension | LAMC 91.9708 | Court-appointed receiver, financial hardship, or documented utility aggregation delay | Receivership/financial docs or utility request confirmation | LADBS portal "Request Time Extension", `EBEWE-RFM-EOT-blank.pdf`, or email |

### 2.4 LADBS 12-Digit Building ID and Public Dataset (`9yda-i4ya`)

- **Format:** Strictly 12 numeric digits (`^\d{12}$`), separate from the 10-digit LA County Assessor AIN/APN and the ESPM Property ID. No synthetic check-digit algorithm exists.
- **Legacy Temporary ID Normalization:** Pre-April 30, 2020 temporary IDs starting with `T` (e.g., `T00001`, `T00021`, `T00321`) permanently convert to 12 digits by replacing `T` with `999` and zero-padding the numeric suffix to 9 digits (`T00021` -> `999000000021`, regex `^T(\d{1,9})$` -> `"999" + digits.padLeft(9, "0")`).
- **Official LA Open Data Socrata Feed (`9yda-i4ya`):**
  - Portal: `https://data.lacity.org/d/9yda-i4ya` (`11,498` disclosed buildings, `96,227` historical rows across 2016-2025).
  - Key fields: `building_id`, `building_address`, `postal_code`, `program_year`, `compliance`, `property_gfa_1`, `primary_property_1`, `number_of_buildings`, `occupancy`, `energy_star_score`, `indoor_water_use`, `indoor_water_use_intensity`, `outdoor_water_use`, `total_ghg_emissions`, `organization`.

---

## 3. ESPM Property Use Details, Export Templates, and v27.0 XML API

### 3.1 Property Use Details & Vision AI Capture Mapping

Universal ESPM fields: Property Name, Address 1, City, State (`CA`), Postal Code (must match NTC Box 1), Country (`US`), Primary Function, Year Built, Construction Status (`Existing`), Gross Floor Area (excluding parking), Occupancy (`%`), Number of Buildings, and `Standard ID - City/Town` = `Los Angeles Building ID` (`12` digits, matching NTC Box 2).

| Primary Property Type | Required for 1-100 Score (Minimums & EPA Defaults) | Vision AI / Field Capture Targets |
| --- | --- | --- |
| **Office** (Financial Office, Bank) | GFA (`>= 1,000 ft2`); Weekly Operating Hours (`min 30`, default `65`); Workers on Main Shift (`min 1`, default `2.3 / 1,000 ft2`); Number of Computers (`min 1`, default `2.0 / 1,000 ft2`); `% Cooled` (default `>= 50%`); Occupancy | Lobby hours plaque OCR -> weekly hours; workstation sweep -> PC/monitor counts and worker proxy; diffusers/thermostats -> `% Cooled` / `% Heated`. |
| **Multifamily Housing** | GFA (`>= 5,000 ft2`); Total Living Units (`>= 20` for score) split by building height: Low-rise (`1-4` stories), Mid-rise (`5-9`), High-rise (`10+`); Bedrooms (default `1.4 / 1,000 ft2`); Irrigated Area (for Water Score) | Exterior story count -> height tier; mailroom/directory OCR -> total living units; common laundry room sweep -> washer/dryer hookup counts. |
| **Retail Store** (Single Store) | GFA (`>= 5,000 ft2`); Single Store (`Yes`), Exterior Entrance (`Yes`); Weekly Operating Hours (`min 30`); Workers (`min 1`); `% Heated` & `% Cooled`; Open/Closed Refrigeration & Walk-in Cooler counts | Storefront entrance check; door hours decal OCR; POS register, open/closed refrigerated case, and walk-in cooler door counts. |
| **Warehouse** (Refrigerated / Non-Refrig) | GFA (`>= 1,000 ft2`, excludes exterior docks); Weekly Hours (`min 30`); Workers (`min 1`); `% Used for Cold Storage` (`<= 50F`, default `0%`); `% Heated` & `% Cooled` | Dock hours signage OCR; insulated panels / strip curtains / evaporators -> cold storage detection; unit heaters / RTUs -> `% Heated/Cooled`. |
| **Hotel** | GFA (`>= 5,000 ft2`); Number of Rooms (`min 1`); Workers (`min 1`); Commercial Food Prep (`Yes/No`); Commercial Refrigeration/Freezer/Icemaker units; `% Heated` & `% Cooled` | Elevator/directory room count OCR; commercial kitchen hood check; corridor icemakers + kitchen walk-ins; PTAC/chiller check. |
| **Parking** (Auxiliary) | Open Lot (`ft2`), Partially Enclosed Garage (`ft2`), Completely Enclosed Garage (`ft2`), Supplemental Heating (`Yes/No`). **Cap:** Total Parking Area `<=` Property GFA | Classify open lot vs. open-bay deck vs. subterranean walled garage with CO exhaust fans; verify absence of supplemental heating. |

### 3.2 ESPM Spreadsheet Import vs. Copy-Paste Architecture

- **Static `Add Properties` Template:** Supports basic property columns only; populates defaults for Use Details and cannot write `Los Angeles Building ID` on creation.
- **Dynamic Custom Upload Templates (`Update Use Details`, `Create Meters`, `Add Bills`):** Generated dynamically per ESPM account with read-only gray Property/Meter ID cells and hidden validation lists. Generating `.xlsx` files from scratch without the user's live template fails upload.
- **Recommended Pre-API MVP Export:**
  1. **Property & Use Details Setup Summary CSV** (plus copyable `Los Angeles Building ID` and Box 1 ZIP),
  2. **Single-Meter Copy-Paste Grids (`.tsv` / `.csv` + 1-Tap Clipboard Copy)** with exact columns `Start Date, End Date, Usage, Cost, Estimation (Yes/No)` for pasting directly into ESPM's Manage Bills page, and
  3. **ESPM v27.0 XML Payload Previews** behind an `ESPMExporter` protocol ready for direct API exchange.

### 3.3 ESPM Web Services v27.0 REST/XML Endpoints (V2 / Preview Reference)

- **Base URLs:** Test `https://portfoliomanager.energystar.gov/wstest/`, Live `https://portfoliomanager.energystar.gov/ws`.
- **Core Sequence:**
  1. `POST /account/{accountId}/property` (`property.xsd`, keep `<notes>` `<= 988` chars).
  2. `GET /property/identifier/list` -> find `Los Angeles Building ID` `id` -> `POST /property/{propertyId}/identifier` (`additionalIdentifier.xsd`).
  3. `POST /property/{propertyId}/propertyUse` and `POST /propertyUse/{propertyUseId}/useDetails` (`propertyUse.xsd`, `characteristics.xsd`).
  4. `POST /property/{propertyId}/meter` (`Electric` in `kWh (thousand Watt-hours)`, `Natural Gas` in `therms`, `Municipally Supplied Potable Water` Mixed Indoor/Outdoor in `ccf`).
  5. **Mandatory Association:** `POST /association/property/{propertyId}/meter` with `<propertyRepresentationType>Whole Property</propertyRepresentationType>` (new meters are excluded from metrics until associated!).
  6. `POST /meter/{meterId}/consumptionData` (`<= 120` entries per call; omit `<demandTracking>` on gas/water).
  7. Pre-flight QA: `GET /property/{propertyId}/reasonsForNoScore?year=YYYY&month=12`, `GET /property/{propertyId}/reasonsForNoWaterScore?year=YYYY&month=12`, and `GET /property/{propertyId}/metrics` (`PM-Metrics` header).
  8. Municipal Data Response API (Live only, after 1 manual click on `dbs.lacity.gov/benchmarkingYYYY`): `GET /reports/customers/{id}/dataRequests?status=ACTIVE` -> `POST .../dataResponses` -> `POST .../{respId}/generate` -> poll `GET .../status` -> `GET .../errors/download?type=EXCEL` -> `POST .../send` -> `GET .../receipt/download`.

---

## 4. LA Utility Ingestion & Multi-Tenant Aggregation Rules

### 4.1 LADWP (Electricity + Mandatory Water)

- **Aggregation Privacy Threshold:**
  - **`>= 3` active meters:** Only the Third-Party Benchmark Request Self-Certification Form is required (no Proof of Ownership, Owner Consent, or Tenant Consent).
  - **`< 3` active meters:** Requires Proof of Ownership (Tax Statement, Recorded Grant Deed, Title Report, or Final Escrow Statement) + Owner Consent (if third party) + Tenant Consent (if tenant-occupied; lease utility-access clause accepted if tenant refuses).
- **LADWP Web Services Setup Rules:**
  1. Apply at `ladwp.com/construction-services/building-benchmarking` (recommended by **March 1**; 4-6 week processing).
  2. **Mandatory Email Verification Gate:** Applicant **must reply** to `usagedata@ladwp.com` confirming all service addresses and meters (including subterranean/attached parking meters) or processing halts indefinitely.
  3. Receive `Property Admin ID` (distinct from 12-digit LADBS Building ID). Never submit a duplicate application for an already-enrolled building (transfers admin and breaks sync).
  4. In ESPM, create one `Electric Aggregate - Whole Building` (`kWh`) and one `Water Aggregate - Whole Building` (`Municipally Supplied Potable Water - Mixed Indoor/Outdoor`, `ccf`, zero manual entries), connect to LADWP (`Building Data Aggregator = Y`), and share with **Full Access** (leaving single-meter number blank).
  5. Note: LADWP reads multi-residential meters bimonthly (`~60` days), creating alternating `0` usage monthly rows that still pass annual EBEWE compliance.

### 4.2 LADWP Multi-Page Commercial Invoice PDF OCR Rules

Parse strictly at the **Service Account (`SA #`, 10 digits)** block level on pages 3+, never the Page 1 master account summary:

| Field | Printed Label / Pattern | Critical Parsing Rule |
| --- | --- | --- |
| Master Account | `ACCOUNT NUMBER` (`10` digits) | Spans multiple meters plus non-benchmark services; never map 1:1 to a single ESPM meter. |
| Service Account | `SA #:` (`\d{10}`) | Primary key per meter block. **Exclude** `LASAN` Sewer, Solid Waste, and standby Fire Service SAs from water/energy totals. |
| Meter Number | `METER NUMBER` | Electric: `PM...` or `M...` (`F` prefix = RF meter). Water: `8-digit` numeric. |
| Compound Water Dials | `SMALL` and `LARGE` rows | Commercial compound water meters print two dial rows under one `METER NUMBER` (e.g., `373 HCF + 177 HCF = 550 HCF`). Sum all dials per SA and verify against `Total HCF used`. |
| Billing Period | `BILLING PERIOD`, `DAYS` | Extract `BILLING PERIOD` (never `BILL DATE` or `DATE DUE`). Flag energy periods `> 65` days. |
| CT Multiplier | `MULTIPLIER`, `TOTAL USED` | Never compute `CURRENT - PREVIOUS` without multiplying by `MULTIPLIER` (e.g., `(7441 - 7389) * 40 = 2,080 kWh`). |
| Water Units | `HCF` (`Total HCF used`) | `1 HCF == 1 ccf` (`748 gallons`). Map directly to ESPM `ccf` (never push raw HCF into gallons/kgal without `* 748` or `* 0.748`). |
| Estimation Flag | `ESTIMATED` or `EST` | Normal bills omit `"Actual"`; default `isEstimated = false` unless `ESTIMATED` / `EST` appears in the SA block. |

### 4.3 SoCalGas (Natural Gas)

- **All-Electric Rule:** If a building has **no physical gas meter**, do not create a Natural Gas meter in ESPM.
- **Aggregation Thresholds (20 CCR 1682):**
  - **Commercial (`0` residential accounts):** `>= 3` active gas accounts -> automatic aggregated data via `eebenchmarking.socalgas.com/ab802/` (no tenant consent; 14-day review / 28-day delivery). `1-2` tenant accounts -> requires dual-signed **CISR** forms with `"EPA Benchmarking"` checked.
  - **Residential / Mixed-Use (`>= 1` residential account):** `>= 5` active gas accounts -> automatic aggregated data; `1-4` accounts -> signed CISR forms (condominiums excluded from statutory AB 802 mandate).
- **Strict Individual Meter Naming Rule:** Disaggregated SoCalGas meters in ESPM must be named using **only the exact 8-digit meter number** (`^\d{8}$`, e.g., `12345678`, zero prefixes, spaces, or labels) or automated uploads fail.

### 4.4 On-Site Solar PV Net-Metering Rules

Let `R` = gross solar generation, `Ru` = solar generated and used onsite, `Rex` = solar exported to grid (`R = Ru + Rex`), `G` = total grid electricity imported, and `N` = net grid consumption billed (`N = G - Rex`). Because EPA applies a `1.0` source factor to onsite solar vs. `2.80` for grid electricity:

- **Never** log gross `R` on a Solar meter alongside net `N` on a Grid meter (the `R + N` fallacy double-counts exported solar and inflates scores), and never log negative solar values.
- **Standard Dual-Meter (`G`, `Ru`, `Rex` known):** Grid meter logs `G`; Solar meter logs `Ru` used onsite and `Rex` exported.
- **Auto-Synced Utility Net Meter (EPA Part 4, 3 meters):** Grid Meter 1 (`N`) + Grid Meter 2 (`Rex`) = `G`, plus Solar Meter 3 (`Ru` + `Rex`).
- **Fallback Without Export Data (EPA Part 3a/3b):** Log both `N` and gross `R` as `Electric - Grid` meters (exact site energy, conservative source factor; use EPA's Part 3b string if `N < 0`).

---

## 5. Pre-Submission Validation Rules Engine (`LA-*` & `PM-*`)

| Rule ID | Layer | Programmatic Assertion | Severity | Consequence & Remediation |
| --- | --- | --- | --- | --- |
| `LA-ID-01` | LADBS | `Los Angeles Building ID` matches `^\d{12}$` (after `T -> 999` normalization) and matches NTC Box 2 | Blocker | Silent LADBS rejection (`Not Complied`). Normalize Temp IDs and verify against NTC. |
| `LA-ID-02` | LADBS | Property `postalCode` is 5 digits matching NTC Box 1 | Blocker | LADBS fails to match Building ID + ZIP tuple. |
| `LA-ID-03` | LADBS | 1:1 Building ID on individual/child profiles `>= 20,000 ft2`; none on Campus Parent | Blocker | Misattributed or rejected campus filing. |
| `LA-FEE-01` | LADBS | Registered for reporting year on `ladbsservices2.lacity.org/ebewe` and `~$64.66` fee marked Paid | Blocker | ESPM receipt alone leaves building `Not Complied`. |
| `LA-WTR-01` | LADBS | `>= 1` active Whole-Property Water meter (`Mixed Indoor/Outdoor`, `ccf`) covering `YYYY-01-01` to `YYYY-12-31` | Blocker | ESPM gives Energy Score without water, but LADBS rejects filing. |
| `LA-CMP-01` | LADBS | Shared-meter campus children use prorated meters (`estimatedValue=true`); Parent excludes duplicates | Blocker | Double-counted campus usage. |
| `PM-COV-01` | ESPM | Every active meter has `MIN(startDate) <= YYYY-01-01` and `MAX(endDate) >= YYYY-12-31` (typically 13 bills) | Blocker | `"Meter has less than 12 full calendar months of data"`; metrics return `N/A`. |
| `PM-GAP-01` | ESPM | Sorted bills per meter satisfy `0 <= (bill[i+1].startDate - bill[i].endDate) <= 1 day` | Blocker | `> 1` day = `"Meter has gaps"`; `< 0` days = `"Meter has overlaps"`. Note shared read dates (`0` days) are valid on LADWP bills. |
| `PM-DUR-01` | ESPM | Energy bill `(endDate - startDate) <= 65 days` | Warning | Suppresses Weather Normalized Site/Source EUI. |
| `PM-MTR-01` | ESPM | `firstBillDate <= MIN(startDate)`; if inactive, `inactiveDate == MAX(endDate)` | Blocker | Even a 1-day `inactiveDate` mismatch suppresses annual metrics. |
| `PM-ASC-01` | ESPM | Every active meter associated as `Whole Property` | Blocker | `"No meters selected for metrics"` (`0` usage reported). |
| `PM-GFA-01` | ESPM | `property.GFA > 0` and `SUM(nonParkingUse.GFA) == property.GFA` | Blocker | Parking must be excluded from ESPM `property.GFA`. |
| `PM-PRK-01` | ESPM | `SUM(Parking Areas) <= property.GFA` | Score Blocker | Suppresses 1-100 ENERGY STAR Score (`N/A`); check standalone garage rule. |
| `PM-USE-01` | ESPM | Sub-threshold secondary uses merged into primary use; non-eligible uses `<= 25%` GFA | Score Blocker | Prevents accidental suppression of 1-100 score. |
| `PM-VAC-01` | ESPM/LADBS | If vacant space `> 10%` of GFA, separate Vacant Property Use created | Warning | Required by LADBS/EPA for Office/Bank/Medical/Courthouse. |
| `PM-OUT-01` | ESPM | Plausible Source EUI and WUI range check | Warning | Catches `40x` missing CT multiplier or `748x` HCF-vs-gallons errors. |
| `PM-DQC-01` | ESPM/LADBS | Zero unresolved `reasonsForNoScore` / `reasonsForNoWaterScore` blockers for `12/31/YYYY` | Gate | Mandatory LADBS check prior to sending Data Request. |

---

## 6. LA Market Pricing & Top Customer Pain Points

- **Market Benchmarks (excluding `~$64.66` LADBS fee):**
  - DIY Prep Kits (FileMyBuilding): `$99/bldg/yr` (manual ESPM entry by owner).
  - Mid-Market SaaS (Touchstone IQ): `~$295/bldg/yr` base.
  - Turnkey LA Consultants (Vert Energy Group, Datum): `$375-$495/bldg/yr` standalone (`$147-$258` bulk promo).
  - Enterprise ESG (Measurabl, EnergyCAP): `$540-$900+/bldg/yr`.
  - DIY Internal Labor (8-15 hrs): `$548-$900` opportunity cost.
- **Seven Real-World LA Bottlenecks Solved by Wattwalk:**
  1. Subterranean basement meter discovery & LADWP's `usagedata@ladwp.com` meter-list verification stall.
  2. Four-portal fragmentation (`LADBS` + `ESPM` + `LADWP` + `SoCalGas`) and `"False Compliance"` ESPM receipts when `$64.66` fee or ID/ZIP parity is missed.
  3. Sub-threshold (`< 3` commercial / `< 5` residential gas) tenant consent chasing and lease PII handling.
  4. Multi-SA LADWP invoices with `40x` CT multipliers, `SMALL + LARGE` compound water dials, and Sewer/Fire exclusions.
  5. Mandatory LA water reporting (`Mixed Indoor/Outdoor` in `ccf`) overlooked by AB 802 energy-only tools.
  6. LADBS portal email lock-in across property manager turnover.
  7. Misrouted Assessor-address notices and `$202 -> $707` penalty cliffs + building permit holds.
