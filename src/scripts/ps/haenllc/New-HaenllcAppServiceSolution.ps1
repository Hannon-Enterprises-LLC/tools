#Requires -Version 7.0
<#
.SYNOPSIS
Creates a .NET 10 ASP.NET Core solution for Azure App Service.
.DESCRIPTION
Stages the scaffold in a temporary folder and validates it before copying
source files into the destination. Never overwrites existing files.
Existing README.md and .gitignore are preserved; any other collision stops
the operation. Does not create Azure resources, commit, push, or deploy.
.EXAMPLE
.\New-HaenllcAppServiceSolution.ps1 -Destination 'C:\working\github\com.haenllc.api'
#>
[CmdletBinding()]
param(
    [string]$Destination = 'C:\working\github\com.haenllc.api',
    [ValidatePattern('^[A-Za-z][A-Za-z0-9]*(\.[A-Za-z][A-Za-z0-9]*)*$')]
    [string]$Namespace = 'Haenllc',
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._-]*$')]
    [string]$SolutionName = 'com.haenllc.api',
    [switch]$SkipValidation
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) {
    throw 'Install the .NET 10 SDK and ensure dotnet is on PATH.'
}

function Invoke-DotNet {
    param([Parameter(Mandatory)][string[]]$Arguments)
    Write-Host ("dotnet " + ($Arguments -join ' ')) -ForegroundColor Cyan
    & dotnet @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "dotnet command failed (exit $LASTEXITCODE): $($Arguments -join ' ')"
    }
}

function Write-Source {
    param([string]$RelativePath, [string]$Content)
    $path = Join-Path $stage $RelativePath
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path)) | Out-Null
    [IO.File]::WriteAllText($path, $Content.Replace('__NS__', $Namespace).Replace('__SOLUTION__', $SolutionName).Replace('__SDK__', $sdkVersion).Replace('__DOLLAR__', '$'), [Text.UTF8Encoding]::new($false))
}

$destinationPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if (Test-Path -LiteralPath $destinationPath -PathType Leaf) {
    throw "Destination is a file: $destinationPath"
}
# Do not try to merge an existing solution or MSBuild configuration.
foreach ($name in @('global.json','Directory.Build.props','Directory.Build.targets','Directory.Packages.props')) {
    if (Test-Path -LiteralPath (Join-Path $destinationPath $name)) {
        throw "Existing build configuration detected ($name). Use a clean destination or review and merge manually."
    }
}
if (Test-Path -LiteralPath $destinationPath -PathType Container) {
    if (Get-ChildItem -LiteralPath $destinationPath -File -Force | Where-Object { $_.Extension -in '.sln','.slnx' }) {
        throw 'An existing solution was detected. This is a new-solution scaffold, not a migration tool.'
    }
}
foreach ($folderName in @('src','tests')) {
    $folderPath = Join-Path $destinationPath $folderName
    if (Test-Path -LiteralPath $folderPath -PathType Container) {
        if (Get-ChildItem -LiteralPath $folderPath -Force | Select-Object -First 1) {
            throw "Existing $folderName directory is not empty. Use a clean destination or migrate manually."
        }
    }
}
# Select the highest installed stable .NET 10 SDK and ASP.NET Core 10 runtime.
$sdkLines = & dotnet --list-sdks
if ($LASTEXITCODE -ne 0) { throw 'Could not list installed SDKs.' }
$sdkVersions = @($sdkLines | ForEach-Object {
    if ($_ -match '^(10\.0\.\d+)\s') { [version]$Matches[1] }
} | Sort-Object -Descending)
if ($sdkVersions.Count -eq 0) { throw 'No stable .NET 10 SDK was detected.' }
$sdkVersion = $sdkVersions[0].ToString()
$runtimeLines = & dotnet --list-runtimes
if ($LASTEXITCODE -ne 0) { throw 'Could not list installed runtimes.' }
$runtimeVersions = @($runtimeLines | ForEach-Object {
    if ($_ -match '^Microsoft\.AspNetCore\.App (10\.0\.\d+)\s') { [version]$Matches[1] }
} | Sort-Object -Descending)
if ($runtimeVersions.Count -eq 0) { throw 'No stable ASP.NET Core 10 runtime was detected.' }
$aspNetVersion = $runtimeVersions[0].ToString()

$stage = Join-Path ([IO.Path]::GetTempPath()) ("haenllc-scaffold-" + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($stage) | Out-Null
Push-Location $stage
try {
    Write-Source 'global.json' @'
{
  "sdk": {
    "version": "__SDK__",
    "rollForward": "latestFeature",
    "allowPrerelease": false
  }
}
'@
    Invoke-DotNet -Arguments @('new','sln','--name',$SolutionName,'--format','slnx')
    $solution = "$SolutionName.slnx"

    $layers = @('Api','Application','Domain','Infrastructure','Contracts')
    $testLayers = @('Domain.UnitTests','Application.UnitTests','Infrastructure.IntegrationTests','Api.IntegrationTests','ArchitectureTests')

    foreach ($layer in $layers) {
        $project = "$Namespace.$layer"
        $sdk = if ($layer -eq 'Api') { 'Microsoft.NET.Sdk.Web' } else { 'Microsoft.NET.Sdk' }
        $apiPackages = if ($layer -eq 'Api') {
            '  <ItemGroup><PackageReference Include="Microsoft.AspNetCore.OpenApi" /></ItemGroup>'
        } else { '' }
        Write-Source "src/$project/$project.csproj" @"
<Project Sdk="$sdk">
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
  </PropertyGroup>
$apiPackages
</Project>
"@
    }

    # Let the installed SDK supply mutually compatible xUnit template versions.
    # Move all direct package versions from test projects into central management.
    $packages = [ordered]@{ "Microsoft.AspNetCore.OpenApi" = $aspNetVersion }
    foreach ($layer in $testLayers) {
        $project = "$Namespace.$layer"
        Invoke-DotNet -Arguments @('new','xunit','--name',$project,'--output',"tests/$project",'--framework','net10.0','--no-restore')
        $projectFile = Join-Path $stage "tests/$project/$project.csproj"
        [xml]$xml = Get-Content -LiteralPath $projectFile -Raw
        foreach ($reference in @($xml.SelectNodes('//PackageReference'))) {
            $id = $reference.GetAttribute('Include')
            $version = $reference.GetAttribute('Version')
            if (-not $version) {
                $versionNode = $reference.SelectSingleNode('Version')
                if ($null -ne $versionNode) {
                    $version = $versionNode.InnerText
                    [void]$reference.RemoveChild($versionNode)
                }
            }
            if (-not $id -or -not $version) {
                throw "Unable to centralize template package: $id"
            }
            if ($packages.Contains($id) -and $packages[$id] -ne $version) {
                throw "Conflicting template package versions: $id"
            }
            $packages[$id] = $version
            $reference.RemoveAttribute('Version')
        }
        if ($layer -eq 'Api.IntegrationTests') {
            $group = $xml.CreateElement('ItemGroup')
            $reference = $xml.CreateElement('PackageReference')
            $reference.SetAttribute('Include','Microsoft.AspNetCore.Mvc.Testing')
            [void]$group.AppendChild($reference)
            [void]$xml.DocumentElement.AppendChild($group)
            $packages['Microsoft.AspNetCore.Mvc.Testing'] = $aspNetVersion
        }
        $xml.Save($projectFile)
        # Remove the generated empty template test only from the staging folder.
        $defaultTest = Join-Path $stage "tests/$project/UnitTest1.cs"
        if (Test-Path -LiteralPath $defaultTest) { Remove-Item -LiteralPath $defaultTest }
    }

    $packageEntries = foreach ($id in ($packages.Keys | Sort-Object)) {
        $safeId = [Security.SecurityElement]::Escape($id)
        $safeVersion = [Security.SecurityElement]::Escape([string]$packages[$id])
        "    <PackageVersion Include=""$safeId"" Version=""$safeVersion"" />"
    }
    $packageContent = @(
        '<Project>',
        '  <PropertyGroup>',
        '    <ManagePackageVersionsCentrally>true</ManagePackageVersionsCentrally>',
        '  </PropertyGroup>',
        '  <ItemGroup>'
    ) + @($packageEntries) + @('  </ItemGroup>','</Project>')
    Write-Source 'Directory.Packages.props' ($packageContent -join [Environment]::NewLine)
    Write-Source 'Directory.Build.props' @'
<Project>
  <PropertyGroup>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
    <EnableNETAnalyzers>true</EnableNETAnalyzers>
    <AnalysisLevel>latest</AnalysisLevel>
    <Deterministic>true</Deterministic>
    <ContinuousIntegrationBuild Condition="'$(CI)' == 'true'">true</ContinuousIntegrationBuild>
  </PropertyGroup>
</Project>
'@
    Write-Source '.editorconfig' @'
root = true

[*]
charset = utf-8
end_of_line = lf
insert_final_newline = true
trim_trailing_whitespace = true

[*.cs]
indent_style = space
indent_size = 4
dotnet_sort_system_directives_first = true
csharp_style_namespace_declarations = file_scoped:suggestion

[*.{csproj,props,slnx,json,yml,yaml}]
indent_style = space
indent_size = 2
'@
    Write-Source '.gitignore' @'
**/bin/
**/obj/
TestResults/
artifacts/
.vs/
.idea/
*.user
*.suo
.env
.env.*
appsettings.Local.json
'@

    # Explicit dependency graph; Domain and Contracts have no dependencies.
    function Add-ProjectReferences {
        param([string]$From, [string[]]$To)
        $fromPath = "src/$Namespace.$From/$Namespace.$From.csproj"
        if ($From -in $testLayers) {
            $fromPath = "tests/$Namespace.$From/$Namespace.$From.csproj"
        }
        foreach ($target in $To) {
            Invoke-DotNet -Arguments @('add',$fromPath,'reference',"src/$Namespace.$target/$Namespace.$target.csproj")
        }
    }
    Add-ProjectReferences 'Application' @('Domain')
    Add-ProjectReferences 'Infrastructure' @('Application','Domain')
    Add-ProjectReferences 'Api' @('Application','Infrastructure','Contracts')
    Add-ProjectReferences 'Domain.UnitTests' @('Domain')
    Add-ProjectReferences 'Application.UnitTests' @('Application')
    Add-ProjectReferences 'Infrastructure.IntegrationTests' @('Infrastructure')
    Add-ProjectReferences 'Api.IntegrationTests' @('Api')

    foreach ($layer in $layers) {
        $project = "$Namespace.$layer"
        Invoke-DotNet -Arguments @('sln',$solution,'add',"src/$project/$project.csproj")
    }
    foreach ($layer in $testLayers) {
        $project = "$Namespace.$layer"
        Invoke-DotNet -Arguments @('sln',$solution,'add',"tests/$project/$project.csproj")
    }

    Write-Source "src/$Namespace.Domain/ServiceName.cs" @'
namespace __NS__.Domain;

// Example value object; replace with actual business concepts.
public sealed record ServiceName
{
    public string Value { get; }

    public ServiceName(string value)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(value);
        Value = value.Trim();
    }
}
'@
    Write-Source "src/$Namespace.Application/ServiceInformation.cs" @'
using __NS__.Domain;

namespace __NS__.Application;

public sealed class ServiceInformation
{
    public ServiceName Name { get; }

    public ServiceInformation(string name) => Name = new ServiceName(name);
}
'@
    Write-Source "src/$Namespace.Contracts/ServiceStatusResponse.cs" @'
namespace __NS__.Contracts;

public sealed record ServiceStatusResponse(string Name, string Status);
'@
    Write-Source "src/$Namespace.Infrastructure/README.md" @'
# Infrastructure
Implement persistence, external HTTP clients and Azure service adapters here.
Keep Azure SDK and vendor-specific packages out of Domain. Add actual
implementations and dependency-specific tests as requirements are established.
'@
    Write-Source "src/$Namespace.Api/Program.cs" @'
using Microsoft.AspNetCore.Diagnostics.HealthChecks;
using __NS__.Application;
using __NS__.Contracts;

var builder = WebApplication.CreateBuilder(args);
builder.Services.AddProblemDetails();
builder.Services.AddHealthChecks();
builder.Services.AddOpenApi();
builder.Services.AddSingleton(new ServiceInformation("__SOLUTION__"));

var app = builder.Build();
app.UseExceptionHandler();
app.UseHttpsRedirection();

app.MapHealthChecks("/health/live", new HealthCheckOptions
{
    Predicate = _ => false
});
app.MapHealthChecks("/health/ready");

// Development-only sample. Protect real business endpoints with authentication.
if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
    app.MapGet("/api/status", (ServiceInformation info) =>
        new ServiceStatusResponse(info.Name.Value, "Ready"));
}

app.Run();

// Required for WebApplicationFactory integration tests.
public partial class Program { }
'@
    Write-Source "src/$Namespace.Api/appsettings.json" @'
{
  "Logging": {
    "LogLevel": {
      "Default": "Information",
      "Microsoft.AspNetCore": "Warning"
    }
  },
  "AllowedHosts": "*"
}
'@
    Write-Source "src/$Namespace.Api/appsettings.Development.json" @'
{
  "Logging": {
    "LogLevel": {
      "Default": "Information",
      "Microsoft.AspNetCore": "Information"
    }
  }
}
'@
    Write-Source "src/$Namespace.Api/Properties/launchSettings.json" @'
{
  "profiles": {
    "https": {
      "commandName": "Project",
      "dotnetRunMessages": true,
      "launchBrowser": false,
      "applicationUrl": "https://localhost:7143;http://localhost:5143",
      "environmentVariables": {
        "ASPNETCORE_ENVIRONMENT": "Development"
      }
    }
  }
}
'@
    Write-Source "tests/$Namespace.Domain.UnitTests/ServiceNameTests.cs" @'
using __NS__.Domain;
using Xunit;

namespace __NS__.Domain.UnitTests;

public sealed class ServiceNameTests
{
    [Fact]
    public void Trims_surrounding_whitespace()
    {
        Assert.Equal("Marketplace", new ServiceName(" Marketplace ").Value);
    }

    [Theory]
    [InlineData("")]
    [InlineData("  ")]
    public void Rejects_blank_service_names(string value)
    {
        Assert.ThrowsAny<ArgumentException>(() => new ServiceName(value));
    }
}
'@
    Write-Source "tests/$Namespace.Application.UnitTests/ServiceInformationTests.cs" @'
using __NS__.Application;
using Xunit;

namespace __NS__.Application.UnitTests;

public sealed class ServiceInformationTests
{
    [Fact]
    public void Retains_the_validated_domain_value()
    {
        var information = new ServiceInformation(" Marketplace ");
        Assert.Equal("Marketplace", information.Name.Value);
    }
}
'@
    Write-Source "tests/$Namespace.Infrastructure.IntegrationTests/InfrastructureTests.cs" @'
using Xunit;

namespace __NS__.Infrastructure.IntegrationTests;

public sealed class InfrastructureTests
{
    [Fact(Skip = "Add an approved Dev/Sandbox dependency and test credentials before enabling.")]
    public void Real_infrastructure_test_requires_configuration()
    {
        // Implement an actual integration assertion before enabling.
        throw new NotImplementedException();
    }
}
'@
    Write-Source "tests/$Namespace.Api.IntegrationTests/HealthEndpointTests.cs" @'
using System.Net;
using Microsoft.AspNetCore.Mvc.Testing;
using Xunit;

namespace __NS__.Api.IntegrationTests;

public sealed class HealthEndpointTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly WebApplicationFactory<Program> _factory;

    public HealthEndpointTests(WebApplicationFactory<Program> factory)
        => _factory = factory;

    [Theory]
    [InlineData("/health/live")]
    [InlineData("/health/ready")]
    public async Task Health_endpoint_returns_success(string path)
    {
        using var client = _factory.CreateClient(new WebApplicationFactoryClientOptions
        {
            BaseAddress = new Uri("https://localhost"),
            AllowAutoRedirect = false
        });
        using var response = await client.GetAsync(path);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }
}
'@
    Write-Source "tests/$Namespace.ArchitectureTests/ProjectDependencyTests.cs" @'
using System.Xml.Linq;
using Xunit;

namespace __NS__.ArchitectureTests;

public sealed class ProjectDependencyTests
{
    [Fact]
    public void Production_projects_respect_dependency_boundaries()
    {
        DirectoryInfo? root = new DirectoryInfo(AppContext.BaseDirectory);
        while (root is not null && !File.Exists(Path.Combine(root.FullName, "__SOLUTION__.slnx")))
            root = root.Parent;
        Assert.NotNull(root);

        var allowed = new Dictionary<string, string[]>
        {
            ["Domain"] = [],
            ["Contracts"] = [],
            ["Application"] = ["Domain"],
            ["Infrastructure"] = ["Application", "Domain"],
            ["Api"] = ["Application", "Infrastructure", "Contracts"]
        };

        foreach (var (layer, permitted) in allowed)
        {
            var name = $"__NS__.{layer}";
            var path = Path.Combine(root!.FullName, "src", name, $"{name}.csproj");
            var document = XDocument.Load(path);
            foreach (var reference in document.Descendants("ProjectReference"))
            {
                var include = (string?)reference.Attribute("Include") ?? "";
                var target = Path.GetFileNameWithoutExtension(include.Replace('\\', '/'));
                Assert.Contains(target, permitted.Select(p => $"__NS__.{p}"));
            }
        }
    }
}
'@
    Write-Source 'AGENTS.md' @'
# Engineering instructions
- Target .NET 10; maintain the existing solution and dependency boundaries.
- Keep domain code independent of HTTP, Azure SDKs and data storage.
- Place external integrations in Infrastructure. Keep API focused on HTTP and DI.
- Use central package versions and stable compatible dependencies.
- Never commit secrets or run tests against Production.
- Implement authentication/authorization before exposing business endpoints.
- Use managed identity for Azure access and Key Vault for vendor secrets.
- Run restore, Release build, tests and API publish before completing changes.
- Do not deploy or create Azure resources without explicit authorization.
'@
    Write-Source 'README.md' @'
# __SOLUTION__
ASP.NET Core .NET 10 solution for Azure App Service.

## Development
- dotnet restore __SOLUTION__.slnx
- dotnet build __SOLUTION__.slnx -c Release --no-restore
- dotnet test __SOLUTION__.slnx -c Release --no-build
- dotnet run --project src/__NS__.Api
- dotnet publish src/__NS__.Api/__NS__.Api.csproj -c Release -o artifacts/publish

Use /health/live and /health/ready for health probing. OpenAPI is available at
/openapi/v1.json in Development. Readiness is a starter
check; add essential dependency checks before production. The sample status
endpoint is Development-only. Configure HTTPS, actual authentication, monitoring,
managed identity and Key Vault before production use.

## GitHub Actions
CI builds and tests the solution. The deploy workflow is manual, default branch
only, and targets the Dev GitHub environment. Configure the Dev environment
with Azure OIDC federation, limited deployment identity permissions, environment
secrets AZURE_CLIENT_ID, AZURE_TENANT_ID, AZURE_SUBSCRIPTION_ID, and environment
variable AZURE_WEBAPP_NAME. Point to an existing Dev App Service with a matching
.NET 10 runtime. Configure deployment approvals and protect the default branch.
No Production deployment or Azure resource provisioning is included.
'@
    Write-Source 'docs/architecture/README.md' @'
# Architecture
Api -> Application, Infrastructure (composition root), Contracts
Application -> Domain
Infrastructure -> Application, Domain
Domain and Contracts -> no production project references.

Keep the application stateless on Azure App Service. Evaluate whether separate
repositories already own shared domain and library code before duplicating it.
Refer to Microsoft Learn Azure App Service and ASP.NET Core documentation.
'@
    Write-Source 'docs/decisions/0001-architecture.md' @'
# ADR 0001: Layered modular monolith
Status: Proposed
Use separate API, Application, Domain, Infrastructure and Contracts projects.
Deploy one API host; do not deploy the class libraries independently.
Revisit when independent release or scaling needs justify additional services.
'@
    Write-Source 'scripts/.gitkeep' ''
    Write-Source '.github/workflows/ci.yml' @'
name: CI
on:
  push:
  pull_request:
permissions:
  contents: read
jobs:
  build-test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-dotnet@v4
        with:
          global-json-file: global.json
      - run: dotnet restore __SOLUTION__.slnx
      - run: dotnet build __SOLUTION__.slnx -c Release --no-restore
      - run: dotnet test __SOLUTION__.slnx -c Release --no-build
      - run: dotnet publish src/__NS__.Api/__NS__.Api.csproj -c Release --no-restore -o artifacts/publish
'@
    Write-Source '.github/workflows/deploy.yml' @'
name: Deploy Dev App Service
on:
  workflow_dispatch:
permissions:
  contents: read
jobs:
  deploy:
    if: github.ref_name == github.event.repository.default_branch
    runs-on: ubuntu-latest
    environment: Dev
    permissions:
      contents: read
      id-token: write
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-dotnet@v4
        with:
          global-json-file: global.json
      - run: dotnet restore __SOLUTION__.slnx
      - run: dotnet build __SOLUTION__.slnx -c Release --no-restore
      - run: dotnet test __SOLUTION__.slnx -c Release --no-build
      - run: dotnet publish src/__NS__.Api/__NS__.Api.csproj -c Release --no-restore -o artifacts/publish
      - uses: azure/login@v2
        with:
          client-id: __DOLLAR__{{ secrets.AZURE_CLIENT_ID }}
          tenant-id: __DOLLAR__{{ secrets.AZURE_TENANT_ID }}
          subscription-id: __DOLLAR__{{ secrets.AZURE_SUBSCRIPTION_ID }}
      - uses: azure/webapps-deploy@v3
        with:
          app-name: __DOLLAR__{{ vars.AZURE_WEBAPP_NAME }}
          package: artifacts/publish
'@

    # Snapshot source files before build; never transfer temporary build output.
    $sourceFiles = @(Get-ChildItem -LiteralPath $stage -Recurse -File -Force |
        ForEach-Object { [IO.Path]::GetRelativePath($stage, $_.FullName) })
    $copyFiles = @()
    foreach ($relative in $sourceFiles) {
        $target = Join-Path $destinationPath $relative
        if (Test-Path -LiteralPath $target) {
            if ($relative -in 'README.md','.gitignore' -and (Test-Path -LiteralPath $target -PathType Leaf)) {
                Write-Warning "Preserving existing $relative"
                continue
            }
            throw "Existing path would be overwritten: $target"
        }
        $parent = [IO.Path]::GetDirectoryName($target)
        while ($parent -and $parent -ne $destinationPath) {
            if (Test-Path -LiteralPath $parent -PathType Leaf) { throw "Directory path conflicts with file: $parent" }
            $parent = [IO.Path]::GetDirectoryName($parent)
        }
        $copyFiles += $relative
    }
    if (-not $SkipValidation) {
        Invoke-DotNet -Arguments @('restore',$solution)
        Invoke-DotNet -Arguments @('build',$solution,'-c','Release','--no-restore')
        Invoke-DotNet -Arguments @('test',$solution,'-c','Release','--no-build')
        Invoke-DotNet -Arguments @('publish',"src/$Namespace.Api/$Namespace.Api.csproj",'-c','Release','--no-restore','-o','artifacts/publish')
    }
    else {
        Write-Warning 'Restore, build, tests, and publish were skipped.'
    }

    [IO.Directory]::CreateDirectory($destinationPath) | Out-Null
    foreach ($relative in $copyFiles) {
        $target = Join-Path $destinationPath $relative
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target)) | Out-Null
        # Explicitly refuse overwrites, including files created after preflight.
        [IO.File]::Copy((Join-Path $stage $relative), $target, $false)
    }
    Write-Host "Created solution: $(Join-Path $destinationPath $solution)" -ForegroundColor Green
    if (-not $SkipValidation) { Write-Host 'Staged restore/build/test/publish succeeded (infrastructure test intentionally skipped).' -ForegroundColor Green }
    Write-Host 'No Azure resources were created or deployed. Review the generated files before committing.'
}
finally {
    Pop-Location
    Remove-Item -LiteralPath $stage -Recurse -Force
}
