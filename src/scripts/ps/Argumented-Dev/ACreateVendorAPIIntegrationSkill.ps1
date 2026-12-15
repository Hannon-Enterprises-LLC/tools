$ZipPath = "$HOME\Downloads\vendor-api-integration.zip"
$SkillPath = ".github\skills"

New-Item -ItemType Directory `
    -Path $SkillPath -Force | Out-Null

Expand-Archive `
    -Path $ZipPath `
    -DestinationPath $SkillPath `
    -Force

code .github/skills/vendor-api-integration/SKILL.md