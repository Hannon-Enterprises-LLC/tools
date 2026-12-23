
#Review the completed Walmart Inventory Design (docs/superpowers/specs/2026-12-23-walmart-inventory-design.md)

$document = Get-Content -Raw "2026-12-23-walmart-inventory-design.md"

# Pipe the prompt via stdin instead of passing it as a CLI argument: large documents
# can push the command line past Windows' ~32K character limit, which fails with
# "The filename or extension is too long" (ERROR_FILENAME_EXCED_RANGE).
"Analyze this document and provide with a executive summary of its contents:`n`n$document" | ollama run qwen2.5-coder:14b