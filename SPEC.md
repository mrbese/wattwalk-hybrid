# MASTER PRODUCT & TECHNICAL SPECIFICATION (MVP)
## Project: Vision-AI Automated Benchmarking App: Los Angeles EBEWE Phase I

### 1. Product Goal & Narrow MVP Scope
Build a focused, mobile-first web application that automates **City of Los Angeles EBEWE Phase I Annual Energy & Water Benchmarking** (due **June 1** every year for buildings **≥ 20,000 sq. ft.**), a mandatory filing that requires **no Professional Engineer (PE) license**.

* **The Core Problem Solved:** Building owners and property managers waste hours manually gathering building operational metrics for ENERGY STAR Portfolio Manager (ESPM), chasing multi-tenant utility meter numbers, and fixing data gaps, or pay consultants $1,500+ to do it.
* **The Solution:** A 4-step guided pipeline using **Vision AI video walkthrough extraction** + **utility bill OCR** to generate a validated, submission-ready **ESPM Bulk Upload package** and **LADBS EBEWE Submission Checklist**.
* **Strict MVP Boundary:** Build **only Workflow 1 (Annual Benchmarking Compliance)**. Exclude physical energy/water audits, rebate calculators, and PE-stamped Phase II workflows for now, while keeping the jurisdiction rules engine modular for future expansion.

---

### 2. Step-by-Step User Workflow

#### Step 1: Building Intake & EBEWE Eligibility Gate
* **Inputs:** Street Address or 12-digit **LADBS Building ID**, Zip Code, Gross Floor Area (`sq. ft.`), Year Built, and Primary Property Use Type (Office, Multifamily, Retail, Warehouse, Hotel, Mixed-Use).
* **Automated Rules Engine Checks:**
  * **Threshold Check:** Confirm `gross_sqft >= 20,000` (if `< 20,000`, inform user they are exempt from LA EBEWE; if `>= 50,000`, notify user that LA EBEWE submission automatically satisfies California AB 802).
  * **Non-PE Benchmarking Exemption Screen:** Ask 3 yes/no questions based on LADBS EBEWE rules:
    1. *Was the building's initial Certificate of Occupancy issued within the last 12 months?*
    2. *Is the building scheduled for demolition within the next year?*
    3. *Did the building have `< 50%` average physical occupancy for the full reporting calendar year?*
    * *(If YES to any: Flag potential non-PE exemption eligibility and output the LADBS Benchmarking Exemption filing instructions).*

#### Step 2: Guided Video Walkthrough (Vision AI -> ESPM Property Use Details)
Guide the user to record or upload a short smartphone video walkthrough of key building zones. Vision AI + OCR processes keyframes into structured JSON mapped directly to **ENERGY STAR Portfolio Manager (ESPM) Property Use Details**:

1. **Main Entrance / Lobby:**
   * Read posted hours of operation -> calculate `weekly_operating_hours`.
2. **Tenant / Workspace Floors:**
   * Detect and count desktop computers, monitors, and laptops -> `number_of_computers` and estimated `workers_on_main_shift`.
3. **Breakrooms / Commercial Kitchens / Retail Areas:**
   * Detect and count commercial refrigerators, freezers, walk-in coolers, and vending machines -> `commercial_refrigeration_units`.
4. **Parking Garage / Lot (if present):**
   * Classify enclosed garage vs. open surface lot -> `parking_gross_sqft` and `parking_type`.
5. **Electrical, Gas & Water Meter Rooms:**
   * Detect all **LADWP Electric**, **LADWP Water**, and **SoCalGas** meters.
   * Extract **Meter Serial Numbers** via OCR and count total active meters per utility (`electric_meter_count`, `water_meter_count`, `gas_meter_count`).
   * Verify heating/cooling presence -> `percent_heated` and `percent_cooled`.

* **1-Tap User Verification Screen:** Display all Vision AI extracted values in a clean confirmation card (e.g., *"65 hrs/week, 38 computers, 2 commercial fridges, 4 LADWP electric meters [IDs: ...]"*) so the user can review and edit any number before moving to Step 3.

#### Step 3: Utility Data Ingestion & LA Meter Aggregation Helper
To pass LA EBEWE Phase I, the property needs **12 consecutive months (Jan 1 - Dec 31 of the prior calendar year)** of whole-building **Electricity (kWh)**, **Water (HCF)**, and **Natural Gas (Therms)** data.

* **Utility Bill PDF Upload (OCR):**
  * Allow drag-and-drop upload of monthly PDF bills from **LADWP** (Electric & Water) and **SoCalGas**.
  * Extract: `utility_provider`, `account_number`, `meter_number`, `billing_start_date`, `billing_end_date`, `consumption_value`, `unit` (`kWh`, `HCF`, `Therms`), and `is_estimated_read`.
* **LA Multi-Tenant Meter Aggregation Logic:**
  * Cross-check uploaded bills against the meter count detected in Step 2.
  * **LADWP (Electric & Water):** If `>= 3` active meters exist (or tenant meters are missing from owner bills), trigger the **LADWP Aggregated Whole-Building Data Wizard**, pre-filling a summary of detected meter numbers and guiding the user to request whole-building data via LADWP's Benchmarking Portal (noting the ~4-6 week turnaround ahead of the June 1 deadline).
  * **SoCalGas:** If `>= 3` active gas accounts exist, instruct the user to request aggregated whole-building data from SoCalGas (no tenant waivers needed for 3+ accounts); if `1-2` tenant accounts exist, generate pre-addressed **SoCalGas Tenant Consent Forms**.
* **ESPM Data Quality Pre-Checker:**
  * Run automated validation before export to catch errors that cause ESPM/LADBS rejections:
    * Missing calendar days (gaps > 1 day between consecutive bills)
    * Overlapping billing dates
    * Missing mandatory utility types (e.g., missing LADWP Water, which is required in LA)
    * Zero-usage or abnormal spike alerts

#### Step 4: Output Generation & LADBS Submission Handoff
Produce a clean, ready-to-submit compliance package:

1. **ESPM-Ready Bulk Upload File (`.xlsx` / `.csv`):**
   * Formatted to match ENERGY STAR Portfolio Manager's official spreadsheet import templates (`Property Info`, `Property Use Details`, and `Meter Consumption` tabs) so the user can upload their building in minutes.
   * *(Architecture Note: Abstract the export generator behind an interface so we can swap in the **ENERGY STAR Portfolio Manager REST/XML Web Services API** in V2).*
2. **LADBS EBEWE Phase I Submission Action Checklist (In-App + Downloadable PDF):**
   * Displays their verified **12-digit LADBS Building ID** and Zip Code for copy-paste.
   * **Task 1:** Register building and pay the `$202` annual LADBS filing fee on `ladbsservices2.lacity.org/EBEWE`.
   * **Task 2:** Upload the generated file into ENERGY STAR Portfolio Manager (`portfoliomanager.energystar.gov`) and add the `LA City Building ID` under Property Identifiers.
   * **Task 3:** Click LADBS's custom Portfolio Manager Data Request link to transmit the report to LADBS before **June 1** (avoiding the `$202` non-compliance fee + `250%` late penalty).
   * **Completion Tracker:** Allow the user to log their LADBS payment confirmation number and ESPM submission date for annual compliance records.

---

### 3. Tech Stack & Database Schema
* **Frontend:** Next.js (App Router, TypeScript, Tailwind CSS): mobile-responsive PWA for camera recording/upload and step-by-step progress tracking.
* **Backend & Storage:** Supabase (PostgreSQL, Auth, Storage buckets for walkthrough videos and utility bill PDFs).
* **AI Layer:** Multimodal Vision LLM (e.g., Gemini 2.5 Pro / Flash) with strict JSON Schema enforcement for video walkthrough analysis and utility bill PDF extraction.

#### Core Database Tables
* `users`: `id`, `email`, `full_name`, `role` (`owner`, `property_manager`, `consultant`)
* `buildings`: `id`, `user_id`, `ladbs_building_id` (12-digit string), `address`, `zip_code`, `gross_sqft`, `year_built`, `primary_use_type`, `exemption_eligible`, `exemption_reason`
* `walkthrough_extractions`: `id`, `building_id`, `video_url`, `weekly_operating_hours`, `computer_count`, `workers_count`, `commercial_fridge_count`, `parking_sqft`, `parking_type`, `detected_meters_json`, `confidence_notes_json`, `confirmed_by_user`
* `utility_meters`: `id`, `building_id`, `provider` (`LADWP_ELECTRIC`, `LADWP_WATER`, `SOCALGAS`), `meter_number`, `account_number`, `is_aggregated`
* `meter_readings`: `id`, `meter_id`, `start_date`, `end_date`, `usage_value`, `unit`, `is_estimated`, `source_pdf_url`
* `benchmarking_submissions`: `id`, `building_id`, `reporting_year`, `validation_issues_json`, `espm_export_url`, `checklist_pdf_url`, `ladbs_fee_paid`, `submitted_to_ladbs_at`

---

### 4. Immediate Build Sequence
1. Initialize Next.js + TypeScript + Tailwind + Supabase project and apply the PostgreSQL schema above.
2. Build **Step 1 (LA Building Intake & EBEWE Eligibility/Exemption Gate)**.
3. Build **Step 2 (Video Upload + Vision AI Extraction Service + 1-Tap Verification Card)**.
4. Build **Step 3 (LADWP/SoCalGas Bill PDF OCR + Multi-Tenant Aggregation Wizard + 365-Day Gap Validator)**.
5. Build **Step 4 (ESPM Bulk Upload `.xlsx`/`.csv` Generator + LADBS Submission Checklist & Tracker)**.
