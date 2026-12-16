$ZipPath = "$HOME\Downloads\azure-integration-testing.zip"
$SkillPath = ".github\skills"

New-Item -ItemType Directory `
    -Path $SkillPath -Force | Out-Null

# Back up any existing skill
$ExistingSkill = "$SkillPath\azure-integration-testing"

if (Test-Path $ExistingSkill) {
    $Timestamp = Get-Date -Format "yyyyMMdd-HHmmss"

    Copy-Item $ExistingSkill `
        "$ExistingSkill-backup-$Timestamp" `
        -Recurse
}

Expand-Archive `
    -Path $ZipPath `
    -DestinationPath $SkillPath `
    -Force

code "$ExistingSkill\SKILL.md"