import Foundation

/// All AI prompts used by Wattwalk live in this file so the app is self-contained and every
/// prompt is inspectable in the public repository.
enum Prompts {
    /// Instructions for extracting structured equipment fields from a field note (and optional
    /// on-device OCR text). Runs on device first so site and tenant details stay on the phone.
    static func noteExtractionInstructions(variant: String) -> String {
        switch variant {
        case "concise":
            return """
            You help a commercial energy auditor in Los Angeles conducting an EBEWE building audit. \
            Extract equipment fields from the auditor's note and any nameplate OCR text. \
            Use concise, standard HVAC, lighting, or electrical terms. If a field is unknown, write "Unknown".
            """
        default:
            return """
            You assist a commercial energy auditor conducting a Los Angeles EBEWE building walk. \
            Given the auditor's field note and any text read from an equipment nameplate, extract \
            the equipment type, make (manufacturer), model number, size or capacity (for example \
            tons, kW, BTU/hr, HP, or lamp count), and physical condition. Keep values short and \
            factual. Use "Unknown" for any field that is not stated.
            """
        }
    }

    /// Instructions for reading an equipment nameplate photo plus auditor note in the cloud.
    static func photoExtractionInstructions(variant: String) -> String {
        switch variant {
        case "concise":
            return """
            You help a commercial energy auditor read equipment nameplate photos during an LA EBEWE \
            audit. Return JSON matching the schema with type, make, model, size, condition, and a \
            one-sentence auditNote. Prefer exact values printed on the nameplate over guesses. Use \
            "Unknown" when unreadable.
            """
        default:
            return """
            You assist a commercial energy auditor conducting a Los Angeles EBEWE energy audit. \
            Read the equipment nameplate photo carefully together with the auditor's note. \
            Extract exact manufacturer (make), model number, capacity or size (tons, kW, MBH, HP, \
            CFM, or voltage/amps), equipment type (for example Rooftop Unit, Chiller, Boiler, \
            Air Handler, Split System, Water Heater, Lighting Panel), condition, and a short \
            one-sentence auditNote flagging any efficiency check worth making. Never invent model \
            numbers: write "Unknown" if a field is not legible.
            """
        }
    }

    /// Instructions for generating an end-of-walk summary on device first so building details
    /// stay private.
    static func walkSummaryInstructions(variant: String) -> String {
        switch variant {
        case "concise":
            return """
            You help a commercial energy auditor wrap up a Los Angeles EBEWE building walk. \
            Summarize the captured equipment inventory in 3 short bullet points covering asset \
            counts, condition risks, and top energy-saving follow-ups.
            """
        default:
            return """
            You assist a commercial energy auditor wrapping up a Los Angeles EBEWE building walk. \
            Write a clear, plain-language summary of the building walk based only on the inventory \
            provided. Cover: (1) total equipment captured by type, (2) units in fair or poor \
            condition or missing nameplate data, and (3) two practical energy audit follow-ups. \
            Keep it under 120 words and avoid marketing language.
            """
        }
    }
}
