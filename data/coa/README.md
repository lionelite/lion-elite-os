# Peptide COAs (one JSON file per lot)

`lib/outreach/clinic-savings-audit.js` attaches a COA to an audit line only when a
file here matches the product (and size, when the file has `size`) **and** passes
`validatePeptideCoa()` in `lib/credentials/validate.js`: real lot, purity >= 98%,
lab report id and date, retest date not passed, `researchUseOnly: true`.

Copy `credentials/templates/peptide-coa.json`, add `"size": "10 mg"`, and fill every
value from the lab's report. `lab.reportUrl` should be the lab's own verification
link or a hosted copy of the PDF.

Never add a COA made from an old lot, an estimate, or an AI-generated image: a
COA a clinic sees is a lab record, and an invented one is a fabricated record.
"Third-party tested" is stated only when `lab.independent` is true.
