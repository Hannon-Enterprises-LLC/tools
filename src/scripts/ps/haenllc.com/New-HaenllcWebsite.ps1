#requires -Version 5.1
<#
.SYNOPSIS
    Creates an independent Hannon Enterprises LLC ASP.NET Core 10 website repository.
.DESCRIPTION
    Creates a new project folder, starter Razor Pages, local Bootstrap assets from
    the SDK template, repository skills, tests, CI, and publishing documentation.
    Never deploys, creates a remote repository, changes DNS or modifies IIS.
.EXAMPLE
    .\New-HaenllcWebsite.ps1 -DestinationRoot 'C:\Working\github'
.EXAMPLE
    .\New-HaenllcWebsite.ps1 -DestinationRoot '.' -SkipGit -SkipValidation
#>
[CmdletBinding()]
param(
    [string]$DestinationRoot = (Get-Location).Path,
    [string]$RepositoryName = 'us-haenllc-website',
    [ValidatePattern('^10\.0\.\d+$')]
    [string]$MvcTestingVersion = '10.0.16',
    [switch]$SkipGit,
    [switch]$SkipValidation
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Invoke-Checked {
    param([string]$Command, [string[]]$Arguments)
    Write-Host ("> {0} {1}" -f $Command, ($Arguments -join ' ')) -ForegroundColor DarkCyan
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Command failed with exit code $LASTEXITCODE."
    }
}

function Write-ProjectFile {
    param([string]$RelativePath, [string]$Content)
    $path = Join-Path $projectRoot $RelativePath
    $dir = Split-Path -Parent $path
    [void][System.IO.Directory]::CreateDirectory($dir)
    [System.IO.File]::WriteAllText($path, $Content + [Environment]::NewLine,
        [System.Text.UTF8Encoding]::new($false))
}

if ($RepositoryName -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]{0,100}$') {
    throw 'RepositoryName must contain only letters, digits, hyphens and underscores.'
}
if (-not (Get-Command dotnet -CommandType Application -ErrorAction SilentlyContinue)) {
    throw 'Install the .NET 10 SDK from https://dotnet.microsoft.com/download/dotnet/10.0 first.'
}
if (-not $SkipGit -and -not (Get-Command git -CommandType Application -ErrorAction SilentlyContinue)) {
    throw 'Install Git or run with -SkipGit.'
}
$sdkLines = & dotnet --list-sdks
if ($LASTEXITCODE -ne 0) { throw 'Unable to enumerate .NET SDKs.' }
$sdk = @($sdkLines | ForEach-Object {
    if ($_ -match '^(10\.0\.\d+)\s+\[') { [version]$Matches[1] }
} | Sort-Object -Descending)
if ($sdk.Count -eq 0) { throw 'A stable .NET 10 SDK is required.' }

$parent = [System.IO.Path]::GetFullPath($DestinationRoot)
$projectRoot = Join-Path $parent $RepositoryName
if (Test-Path -LiteralPath $projectRoot) {
    throw "Destination already exists: $projectRoot. Nothing was overwritten."
}
[void][System.IO.Directory]::CreateDirectory($projectRoot)
$web = 'src/Hannon.Enterprises.Web/Hannon.Enterprises.Web.csproj'
$tests = 'tests/Hannon.Enterprises.Web.Tests/Hannon.Enterprises.Web.Tests.csproj'
$solution = 'Hannon.Enterprises.Web.sln'
Push-Location -LiteralPath $projectRoot
try {
    Write-ProjectFile 'global.json' (@{
        sdk = @{ version = $sdk[0].ToString(); rollForward = 'latestFeature'; allowPrerelease = $false }
    } | ConvertTo-Json -Depth 4)
    Invoke-Checked dotnet @('new','sln','--name','Hannon.Enterprises.Web','--format','sln')
    Invoke-Checked dotnet @('new','webapp','--name','Hannon.Enterprises.Web','--output','src/Hannon.Enterprises.Web','--framework','net10.0','--no-restore')
    Invoke-Checked dotnet @('new','xunit','--name','Hannon.Enterprises.Web.Tests','--output','tests/Hannon.Enterprises.Web.Tests','--framework','net10.0','--no-restore')
    Invoke-Checked dotnet @('sln',$solution,'add',$web,$tests)
    Invoke-Checked dotnet @('add',$tests,'reference',$web)
    Invoke-Checked dotnet @('add',$tests,'package','Microsoft.AspNetCore.Mvc.Testing','--version',$MvcTestingVersion,'--no-restore')
    Invoke-Checked dotnet @('new','gitignore')

    $webRoot = Join-Path $projectRoot 'src/Hannon.Enterprises.Web'
    $bootstrapCss = 'wwwroot/lib/bootstrap/dist/css/bootstrap.min.css'
    $bootstrapJs = 'wwwroot/lib/bootstrap/dist/js/bootstrap.bundle.min.js'
    if (-not (Test-Path (Join-Path $webRoot $bootstrapCss)) -or -not (Test-Path (Join-Path $webRoot $bootstrapJs))) {
        throw 'Bootstrap files were not found in the expected Razor Pages template paths. Review the installed SDK template; no CDN fallback is used.'
    }

    # Remove only generated sample files inside this newly created repository.
    foreach ($sample in @('Pages/Index.cshtml.cs','Pages/Privacy.cshtml','Pages/Privacy.cshtml.cs','Pages/Shared/_Layout.cshtml.css','wwwroot/favicon.ico')) {
        $p = Join-Path $webRoot $sample
        if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p }
    }
    $sampleTest = Join-Path $projectRoot 'tests/Hannon.Enterprises.Web.Tests/UnitTest1.cs'
    if (Test-Path -LiteralPath $sampleTest) { Remove-Item -LiteralPath $sampleTest }

    # Expose the generated top-level entry point for WebApplicationFactory.
    $program = Join-Path $webRoot 'Program.cs'
    $programText = [System.IO.File]::ReadAllText($program)
    if ($programText -notmatch 'public\s+partial\s+class\s+Program') {
        [System.IO.File]::AppendAllText($program, "`r`npublic partial class Program { }`r`n")
    }

    Write-ProjectFile 'src/Hannon.Enterprises.Web/Pages/Shared/_Layout.cshtml' @'
<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <meta name="description" content="Hannon Enterprises LLC develops marketplace and system integration solutions." />
    <meta name="robots" content="noindex,nofollow" />
    <title>@ViewData["Title"] | Hannon Enterprises LLC</title>
    <link rel="stylesheet" href="~/lib/bootstrap/dist/css/bootstrap.min.css" asp-append-version="true" />
    <link rel="stylesheet" href="~/css/site.css" asp-append-version="true" />
</head>
<body>
    <a class="visually-hidden-focusable p-2" href="#main">Skip to content</a>
    <header class="site-header">
        <nav class="navbar navbar-expand-md navbar-dark container" aria-label="Primary">
            <a class="navbar-brand fw-semibold" asp-page="/Index">Hannon Enterprises LLC</a>
            <button class="navbar-toggler" type="button" data-bs-toggle="collapse" data-bs-target="#siteNav" aria-controls="siteNav" aria-expanded="false" aria-label="Toggle navigation"><span class="navbar-toggler-icon"></span></button>
            <div id="siteNav" class="collapse navbar-collapse">
                <ul class="navbar-nav ms-auto">
                    <li class="nav-item"><a class="nav-link" asp-page="/About">About</a></li>
                    <li class="nav-item"><a class="nav-link" asp-page="/Solutions">Solutions</a></li>
                    <li class="nav-item"><a class="nav-link" asp-page="/Integrations">Integrations</a></li>
                </ul>
            </div>
        </nav>
    </header>
    <main id="main" tabindex="-1">@RenderBody()</main>
    <footer class="container py-4 border-top mt-5"><small>Hannon Enterprises LLC | Texas, United States</small></footer>
    <script src="~/lib/bootstrap/dist/js/bootstrap.bundle.min.js" asp-append-version="true"></script>
    @await RenderSectionAsync("Scripts", required: false)
</body>
</html>
'@

    Write-ProjectFile 'src/Hannon.Enterprises.Web/Pages/Index.cshtml' @'
@page
@{ ViewData["Title"] = "Home"; }
<section class="hero py-5">
    <div class="container py-md-5">
        <div class="col-lg-8">
            <h1 class="display-4 fw-bold">Connecting marketplaces through smart technology.</h1>
            <p class="lead">Hannon Enterprises LLC combines online commerce with software engineering, developing solutions to simplify marketplace operations and system integration.</p>
            <a class="btn btn-light btn-lg" asp-page="/Solutions">Explore our work</a>
        </div>
    </div>
</section>
<section class="container py-5" aria-labelledby="business-heading">
    <h2 id="business-heading">Our business areas</h2>
    <div class="row g-4 mt-1">
        <div class="col-md-6"><article class="card h-100 p-4"><h3 class="h4">Marketplace commerce</h3><p>Online selling and the operational needs of independent sellers.</p><a asp-page="/Integrations">Marketplace focus</a></article></div>
        <div class="col-md-6"><article class="card h-100 p-4"><h3 class="h4">Software and system integration</h3><p>Developing API-driven inventory and workflow solutions with .NET and Azure.</p><a asp-page="/Solutions">Technology focus</a></article></div>
    </div>
</section>
'@

    Write-ProjectFile 'src/Hannon.Enterprises.Web/Pages/About.cshtml' @'
@page
@{ ViewData["Title"] = "About"; }
<section class="container py-5"><h1>About Hannon Enterprises LLC</h1><p class="lead">A Texas business combining marketplace commerce with software development.</p><p>Our development focus is helping independent sellers connect systems and simplify day-to-day operations.</p></section>
'@

    Write-ProjectFile 'src/Hannon.Enterprises.Web/Pages/Solutions.cshtml' @'
@page
@{ ViewData["Title"] = "Solutions"; }
<section class="container py-5"><h1>Software and integration development</h1><p class="lead">Our current development focus includes API integrations, inventory workflows, and cloud-connected automation.</p><div class="row g-4"><div class="col-md-4"><h2 class="h4">API development</h2><p>Building integrations using C# and ASP.NET Core.</p></div><div class="col-md-4"><h2 class="h4">Inventory workflows</h2><p>Exploring automation to improve marketplace operations.</p></div><div class="col-md-4"><h2 class="h4">Cloud technology</h2><p>Developing systems using Microsoft Azure services.</p></div></div></section>
'@

    Write-ProjectFile 'src/Hannon.Enterprises.Web/Pages/Integrations.cshtml' @'
@page
@{ ViewData["Title"] = "Marketplace integrations"; }
<section class="container py-5"><h1>Marketplace integrations</h1><p>Our integration development focuses on independent seller workflows across these marketplaces. Individual capabilities are under development.</p><ul class="list-group list-group-flush col-lg-6"><li class="list-group-item">Walmart Marketplace</li><li class="list-group-item">Amazon</li><li class="list-group-item">eBay</li></ul></section>
'@

    Write-ProjectFile 'src/Hannon.Enterprises.Web/wwwroot/css/site.css' @'
body { color: #162b3e; background: #fff; font-family: system-ui, sans-serif; }
.site-header, .hero { background: #10253d; color: #fff; }
.hero { min-height: 24rem; display: flex; align-items: center; }
.hero .lead { color: #e1edf4; max-width: 60ch; }
.navbar .nav-link { color: #edf4f9; }
a:focus-visible, button:focus-visible { outline: 3px solid #c47c23; outline-offset: 3px; }
.card { border-color: #d6e0e7; border-radius: 1rem; }
@media (prefers-reduced-motion: reduce) { *, *::before, *::after { scroll-behavior: auto !important; } }
'@

    Write-ProjectFile 'tests/Hannon.Enterprises.Web.Tests/WebsiteTests.cs' @'
using System.Net;
using Microsoft.AspNetCore.Mvc.Testing;
using Xunit;

namespace Hannon.Enterprises.Web.Tests;

public class WebsiteTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly WebApplicationFactory<Program> _factory;
    public WebsiteTests(WebApplicationFactory<Program> factory) => _factory = factory;

    [Theory]
    [InlineData("/", "Connecting marketplaces")]
    [InlineData("/About", "About Hannon Enterprises LLC")]
    [InlineData("/Solutions", "Software and integration development")]
    [InlineData("/Integrations", "Marketplace integrations")]
    public async Task PublicPage_ReturnsExpectedHtml(string path, string heading)
    {
        using var client = _factory.CreateClient(new WebApplicationFactoryClientOptions
        {
            BaseAddress = new Uri("https://localhost"), AllowAutoRedirect = false
        });
        using var response = await client.GetAsync(path);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("text/html", response.Content.Headers.ContentType?.MediaType);
        var content = await response.Content.ReadAsStringAsync();
        Assert.Contains(heading, content);
        Assert.Contains("noindex,nofollow", content);
    }

    [Theory]
    [InlineData("/lib/bootstrap/dist/css/bootstrap.min.css")]
    [InlineData("/lib/bootstrap/dist/js/bootstrap.bundle.min.js")]
    [InlineData("/css/site.css")]
    public async Task LocalAssets_ReturnSuccess(string path)
    {
        using var client = _factory.CreateClient(new WebApplicationFactoryClientOptions
        {
            BaseAddress = new Uri("https://localhost"), AllowAutoRedirect = false
        });
        using var response = await client.GetAsync(path);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }
}
'@

    Write-ProjectFile 'AGENTS.md' @'
# Repository instructions

This repository is the public marketing website for Hannon Enterprises LLC, haenllc.com. Read the repository skills under .agents/skills before relevant work. This project is separate from private marketplace integration services.

- Use .NET 10 Razor Pages, local Bootstrap, minimal JS, semantic HTML and existing project conventions.
- Use haenllc-website for website design/content, website-quality for review/testing, and iis-release-preparation for deployment planning.
- Confirm company claims, photos, licensing and contact details; do not invent partnerships or project status.
- Default to local development and non-production testing only. No production secrets, router changes, DNS changes, live Azure changes or deployment without explicit permission.
- Run dotnet restore, dotnet build -c Release and dotnet test -c Release; report failures and limitations.
- Keep staging noindex and do not remove the safeguard before approved launch.
- Do not commit secrets, certificates, build output, personal addresses, customer information, or private API URLs.

'@

    Write-ProjectFile '.agents/skills/website-quality/SKILL.md' @'
---
name: website-quality
description: Review and test the Hannon Enterprises website for .NET 10, Bootstrap, responsive layouts, accessibility, image licensing, SEO, and safe staging behavior before release.
---

Read AGENTS.md and the design reference at ../haenllc-website/references/design-and-content.md. Run restore, build, xUnit tests and publish on the website project. Run a local preview and inspect pages at mobile and desktop sizes; test keyboard access, navigation, image loading, headings, contrast, and no horizontal overflow. Verify assets are local and licensed, and no internal information is exposed. Confirm noindex for staging and approved metadata for production. Add regression tests for defects; distinguish automated, manual and unperformed checks. Do not deploy.

'@

    Write-ProjectFile '.agents/skills/iis-release-preparation/SKILL.md' @'
---
name: iis-release-preparation
description: Prepare safe IIS release artifacts and deployment plans for haenllc.com on Windows Server, including HTTPS, Cloudflare DNS, verification, backups and rollback.
---

Read AGENTS.md and ../haenllc-website/references/iis-deployment.md. Inspect existing CI/CD, runtime and hosting requirements. Build and test before producing an isolated Release publish artifact. Verify no secrets or dev files and document host bindings, certificates, least privilege, backup, rollback, and post-release smoke tests. Preserve email DNS records and other sites. Keep PR workflow build-only. Never deploy or change live DNS, firewall, IIS, Azure or GitHub settings without explicit authorization. Never disable TLS verification.

'@

    Write-ProjectFile '.agents/skills/haenllc-website/SKILL.md' @'
---
name: haenllc-website
description: Build, redesign, extend, or review the public Hannon Enterprises LLC corporate website at haenllc.com using Bootstrap, professional photographs, truthful company content, accessible responsive pages, and IIS-ready deployment files. Use for company homepages, About, marketplace integration and services pages, image selection, SEO, and website deployment preparation.
---

# Build the Hannon Enterprises LLC website

## Discover and plan

- Read repository instructions, existing project files, brand assets, site copy, and deployment configuration before making changes. Preserve working components, API contracts, and unrelated files.
- Read [company-profile.md](references/company-profile.md) for the company context and distinction between known activities, planned capabilities, and unverified claims.
- Read [design-and-content.md](references/design-and-content.md) for the Bootstrap layout, content model, image requirements, and acceptance criteria.
- Determine requested pages, approved messaging, contact details, existing logo, and hosting model. Ask only about missing information that materially affects the work; use clearly documented defaults for other decisions.
- If starting from an empty project, default to a lightweight static HTML5 site with Bootstrap 5, CSS, and minimal JavaScript. Prefer the existing ASP.NET Core .NET 10 Razor Pages/MVC architecture if adding to an existing .NET site, or if server-side features require it. Do not add a backend merely to serve marketing copy.
- Keep the public website independent of internal marketplace integration services and administrative endpoints. Do not put credentials, customer data, or internal infrastructure details in the website.

## Implement

1. Prepare a content outline and page structure; identify claims and images needing approval. Use real company activities, not invented achievements.
2. Design a distinctive, professional corporate site using Bootstrap containers, responsive grid, accessible navbar, cards, buttons, and utilities. Add a small custom stylesheet for visual identity. Use existing approved brand assets where available.
3. Source or generate realistic professional imagery for the hero, marketplace operations, software engineering, and integration sections. Obtain permission or use properly licensed assets; store optimized local copies and a provenance manifest. Never present stock or generated photography as actual company premises, employees, or customers.
4. Implement the site in the repository's established structure; include semantic HTML, responsive image sizes, meaningful alt text, useful links, metadata, and navigable footer. Use consistent reusable components and pinned, verified dependencies. Do not create an apparently functional contact form unless there is a working secure submission handler. If contact details are unavailable, omit the corresponding action until verified.
5. Add deployment preparation using [iis-deployment.md](references/iis-deployment.md). Produce a release-ready artifact if requested but do not alter live IIS, DNS, port forwarding, GitHub protection rules, Azure resources or secrets without explicit authorization.
6. Build and test the actual implementation. For static sites, serve locally via HTTP and check pages; for .NET, restore, build, test and publish using the existing project conventions. Inspect rendered pages on mobile and desktop where browser access is available. Check navigation, image loading, keyboard use, contrast, responsive overflow, metadata, and absence of broken links or secrets. Test any working contact form using safe test data, without sending to real customers.
7. Report changed files, local preview steps, build/test results, deployment instructions, image licensing and any unverified copy or blocked tests. Clearly distinguish what was implemented, tested, and not tested. Never claim the site was published unless independently verified.

## Completion standard

Deliver an attractive, readable, accessible site communicating what Hannon Enterprises LLC does today and what it is developing. Include genuine or clearly illustrative photography, not empty image placeholders in a release build. Keep company-specific branding/content centralized where practical so future updates are easy. Do not ship fabricated testimonials, partnership badges, statistics, or security certifications.
'@

    Write-ProjectFile '.agents/skills/haenllc-website/references/company-profile.md' @'
# Company profile and copy guardrails

## Established context

- Name: Hannon Enterprises LLC
- Public domain: haenllc.com
- Region: Texas, United States; Dallas–Fort Worth area (do not publish a private address).
- Business areas: online marketplace selling and software/system integration development for independent sellers.
- Marketplace focus: Walmart Marketplace, Amazon and eBay.
- Technical focus: C# / ASP.NET Core, .NET, APIs, Azure cloud services, event-driven automation, and secure integrations.
- The owner has been developing an integration API for vendor platforms with a focus on inventory, authentication, and automated integration testing. Treat individual integrations as in development unless their production availability is evidenced and approved.

## Suggested positioning (draft, not approved claims)

Headline: Connecting marketplaces through smart technology.

Subheadline: Hannon Enterprises LLC combines online commerce experience with software engineering to develop solutions that simplify marketplace operations and system integration.

Use two clearly distinguished business areas:
- Marketplace commerce: online selling and the practical operational needs of independent sellers.
- Software and system integration: building solutions for inventory synchronization, API integration, workflow automation and cloud-connected systems.

Describe intended benefits as objectives (e.g., "designed to reduce manual work"), not guaranteed results. Describe order, catalog, reporting and cross-platform inventory capabilities only as supported features or planned areas if verified. Do not imply that every capability is already available or offered as a paid service.

Potential homepage sections: hero, company overview, marketplace commerce, integration technology, current development focus, contact. Consider separate About, Solutions, Marketplace Integrations and Contact pages if content merits them.

## Verify before publication

- Official logo, colors, legal business address if appropriate, business email, contact number, approved public profile and marketplace storefront links.
- Exact current products, supported integration endpoints, service offerings, release status, partnerships, consulting availability, and any credentials or certifications.
- Avoid naming private GitHub repositories, home server addresses, API endpoints, infrastructure settings, customer details or private biographies unless expressly approved for publication.
- Do not assert official Amazon/eBay/Walmart partnerships or use their brand marks without permission. Plain text marketplace names are sufficient.
- Never invent leadership/team size, customer counts, case studies, reviews, revenue, years in business, geographic coverage or contact details. If evidence is missing, omit or label draft copy in the review report, not as a visible placeholder on a production page.
'@

    Write-ProjectFile '.agents/skills/haenllc-website/references/design-and-content.md' @'
# Bootstrap design and content standards

## Visual direction

Create a polished business-to-business corporate site, not a generic dashboard or ecommerce storefront unless requested. Use an approved logo and palette first. Otherwise propose navy/ink, white, restrained teal accents, generous whitespace and a readable sans-serif. Center the design around photography and concise informative copy; avoid decorative labels, repetitive headlines, excessive gradients, and irrelevant animations.

- Hero: original or licensed photo of marketplace fulfillment or software/commerce work; compelling heading and one useful CTA to a real destination. Keep text legible on every screen.
- Company overview: describe retail/ecommerce and technical development in straightforward language.
- Business areas: two or three substantial sections with photo and copy; alternate image/text layout where appropriate.
- Marketplace integration: text names for Walmart, Amazon, eBay, with honest status language and no unauthorized logos.
- Technology focus: illustrate API/cloud/inventory work with real or clearly illustrative visuals, not secret-bearing screenshots.
- Contact: only verified public contact channels; footer with company name, domain and links to real pages. Include privacy notice if personal information is collected; get owner approval rather than asserting legal compliance.

## Bootstrap implementation

Use supported Bootstrap 5.x, pinned to a specific version verified from https://getbootstrap.com/. Prefer local assets for production so external CDNs are not required; if a CDN is needed, use official integrity and crossorigin attributes. Retain dependency licenses. Use responsive containers, grid, navbar collapse, utilities and sensible semantic section hierarchy. Keep custom CSS separate from framework files. Avoid unnecessary JS, tracking, third-party embeds and large dependencies. Add a skip link, visible focus, correct button/link semantics, mobile menu controls, sufficient color contrast, and support reduced motion. Aim for WCAG 2.2 AA; test rather than claiming certification.

Suggested static layout (adapt to existing repository):

- index.html
- about.html
- solutions.html
- integrations.html
- contact.html (when meaningful)
- assets/css/site.css
- assets/js/site.js (only if required)
- assets/vendor/bootstrap/
- assets/images/
- assets/images/image-credits.md (keep outside public deploy output if it contains internal notes)
- robots.txt, sitemap.xml, favicon
- web.config (only when needed; coordinate with existing IIS configuration)

Use descriptive titles/meta descriptions, canonical URLs under https://haenllc.com, Open Graph image, one primary H1 per page, consistent navigation, sitemap only for final public routes. Do not index staging environments. Use accessible fluid typography and responsive img/picture elements with explicit dimensions; prioritize hero image, lazy-load below fold.

## Photography workflow

1. Reuse company-approved logo, product or work photos where provided; never reconstruct the logo from guesswork.
2. If unavailable, use image generation or search for appropriately licensed realistic photos: ecommerce packing and inventory shelves, laptop-based engineering, cloud-connected commerce, warehouse operations. Choose diverse compositions and meaningful context; avoid visible brands, customer shipping labels, copyrighted UI, private information, or fake company signage.
3. Verify usage rights before downloading, save assets locally, compress to WebP or AVIF with a broadly supported fallback where needed; use suitable image sizes (hero around 1600px wide, cards around 800px wide, adjusted to actual layout).
4. Maintain image credits/provenance: local filename, creator/source URL or generated status, license/permission, intentional use. Don't hotlink or use unknown-license photos. Use empty alt for decorative images; informative alt describes meaning rather than repeating headings.
5. If image tools or licensed imagery are unavailable, deliver a clearly marked preview and an asset list with intended photos; do not substitute fake remote URLs or claim release readiness.

## Validation checklist

- All internal links, menu collapse, CTAs and paths work under local HTTP; no accidental placeholder links or broken images.
- Inspect at 375px, 768px, 1024px and 1440px widths; ensure readable text, no horizontal overflow and appropriately cropped imagery.
- Verify keyboard navigation, focus states, labels, contrast, reduced-motion preferences, and heading structure. Run an accessibility audit if tooling is available.
- Check console errors, network failures, build warnings, asset sizes, missing metadata and external links. Run HTML/link checks, Lighthouse or equivalent if available; report actual results and limitations.
- No private IPs, tokens, credentials, internal URLs, sample customer records or secret files in deployable assets.
- Confirm any form works end-to-end with test inputs and validate server-side. If not implemented, remove the form instead of simulating success.
- Check claims with the company profile and owner-provided evidence. Document outstanding items and confirm release output excludes source-control files and development artifacts.
'@

    Write-ProjectFile '.agents/skills/haenllc-website/references/iis-deployment.md' @'
# IIS deployment preparation

Target: Windows Server 2022 IIS for haenllc.com. Verify actual environment before giving commands. Use official Microsoft / Cloudflare documentation for current configuration requirements.

## Static website

- Publish a clean output folder containing only public HTML, CSS, JS, approved media, vendor libraries and any required web.config.
- Use a dedicated site directory such as C:\Sites\haenllc.com rather than replacing the default IIS welcome site or placing source files under the web root.
- Confirm IIS Static Content, Default Document, appropriate MIME types for assets, and a dedicated least-privilege application pool identity with read access. Use index.html as default document. Avoid directory browsing.
- Plan host bindings for haenllc.com and www only when both hostnames are approved/configured. Preserve existing sites and certificates; check binding conflicts before changes.

## ASP.NET Core site (when existing architecture or requirements justify it)

- Use .NET 10 if starting a .NET project or consistent with the existing repository. Install the compatible ASP.NET Core Hosting Bundle on IIS; verify runtime and hosting requirements with Microsoft docs.
- Use the existing .sln/project conventions; run dotnet restore, dotnet build, dotnet test where appropriate, and dotnet publish on the web project with Release configuration, e.g. dotnet publish <web-project.csproj> -c Release -o <staging-output>.
- Use the generated web.config and dedicated app pool as appropriate; don't copy secrets from development configuration. Provide a health check only if required, without revealing metadata. Do not expose Swagger or admin APIs on the public marketing site unless expressly approved.
- Use server-side validation, anti-forgery, rate limits and safe email delivery for any contact form. Keep credentials out of source and deployment bundles; use approved server-side secret storage.

## HTTPS, DNS and release

- Prefer Cloudflare Tunnel for Internet exposure without opening inbound router ports, when permitted by the user's chosen architecture. Route only the website; no public admin, RDP, SMB, database, or Ollama endpoints.
- If using direct Spectrum port forwarding as previously discussed, verify public IP, internal reservation, HTTPS IIS binding and trusted certificate; do not enable forwarding or change firewall rules yourself without authorization. Where using Cloudflare proxy with origin HTTPS, use Full (strict) and a valid hostname-matching origin certificate. Do not recommend Flexible or bypassing certificate verification.
- Verify the actual DNS hostnames and certificate path. Preserve MX/TXT email/verification records. Avoid opening a public development port or using a self-signed certificate for public direct browser access.
- Make staging build and deployment instructions separate. Before production deployment, require user authorization, confirm site and app pool, backup existing content/config, review changes, and provide rollback. For CI/CD, use GitHub Actions build/test/artifact stages, least privilege, protected production environment and approved release branches; never allow pull-request jobs to deploy or access production secrets.
- Test local site, approved staging URL, and DNS/TLS/public accessibility only after authorized deployment. Verify all assets, redirects and navigation; report actual outcomes without claiming success from a build alone.

Official starting references:
- https://learn.microsoft.com/en-us/iis/
- https://learn.microsoft.com/en-us/aspnet/core/host-and-deploy/iis/
- https://developers.cloudflare.com/tunnel/
- https://developers.cloudflare.com/ssl/origin-configuration/ssl-modes/full-strict/
'@

    Write-ProjectFile '.github/workflows/ci.yml' @'
name: Website CI
on:
  pull_request:
  push:
    branches: [main]
  workflow_dispatch:
permissions:
  contents: read
jobs:
  verify:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          persist-credentials: false
      - uses: actions/setup-dotnet@v4
        with:
          dotnet-version: '10.0.x'
      - run: dotnet restore Hannon.Enterprises.Web.sln
      - run: dotnet build Hannon.Enterprises.Web.sln -c Release --no-restore
      - run: dotnet test Hannon.Enterprises.Web.sln -c Release --no-build --logger trx --results-directory TestResults
      - run: dotnet publish src/Hannon.Enterprises.Web/Hannon.Enterprises.Web.csproj -c Release --no-build --output artifacts/publish
      - uses: actions/upload-artifact@v4
        if: always()
        with:
          name: test-results
          path: TestResults/
          if-no-files-found: warn
      - uses: actions/upload-artifact@v4
        with:
          name: website-publish
          path: artifacts/publish/
          if-no-files-found: error

'@

    Write-ProjectFile '.github/prompts/build-website.prompt.md' @'
---
description: Build the Hannon Enterprises LLC corporate website
---
Read AGENTS.md and .agents/skills/haenllc-website/SKILL.md and its references. Implement the professional Bootstrap corporate website in the existing .NET 10 Razor Pages project. Use approved company photos or properly licensed/generated illustrative imagery, optimize and record provenance. Describe both e-commerce and system integration honestly. Run .agents/skills/website-quality/SKILL.md before reporting. Do not deploy or remove noindex without explicit approval.

'@

    Write-ProjectFile 'docs/image-plan.md' @'
# Website image plan

The starter contains no photos yet. Use the haenllc-website skill to obtain approved company photography or licensed/generated illustrative visuals.

| Intended asset | Visual direction | Status |
|---|---|---|
| hero.webp | Commerce and software integration | Needed |
| commerce.webp | Inventory, packing, shipping | Needed |
| integration.webp | Software engineering and cloud APIs | Needed |
| inventory.webp | Marketplace inventory operations | Needed |

Place approved optimized binaries in src/Hannon.Enterprises.Web/wwwroot/images. Record filename, source, license/permission and generated/illustrative status here. Do not use fake or unlicensed images, private customer data, or public claims of actual company facilities based on illustrations.

'@

    Write-ProjectFile 'README.md' @'
# Hannon Enterprises LLC website

Initial .NET 10 Razor Pages scaffold for haenllc.com using the installed SDK template's local Bootstrap assets. Draft marketing copy and noindex are intentional. The full visual design, approved photographs, verified contact channels, metadata, logo and launch readiness are future tasks.

## Develop

```powershell
dotnet restore
dotnet build -c Release
dotnet test -c Release
dotnet run --project src/Hannon.Enterprises.Web
```

Open the localhost address printed by the server. If the local HTTPS certificate is missing, use dotnet dev-certs https --trust on your development workstation (not for production).

## Build with Codex

From repository root, use $haenllc-website to implement the corporate website, with $website-quality to validate and $iis-release-preparation to prepare deployment. The prompt is also available at .github/prompts/build-website.prompt.md.

## Publish locally

```powershell
dotnet publish src/Hannon.Enterprises.Web -c Release -o artifacts/publish
```

A publish creates files only; do not copy to production without approval. Review .agents/skills/haenllc-website/references/iis-deployment.md. CI validates and packages, never deploys.

## Launch checklist

Approve copy, branding, pictures, contact information, accessibility and privacy requirements. Confirm production indexing/canonical metadata and HTTPS. Verify actual IIS hosting bundle, routes, existing site backup, DNS and rollback. Do not publish draft pages.

'@

    Write-ProjectFile 'src/Hannon.Enterprises.Web/wwwroot/images/.gitkeep' @'

'@


    # Keep publication artifacts and local test results out of Git.
    Add-Content -LiteralPath (Join-Path $projectRoot '.gitignore') -Value "`r`nartifacts/`r`nTestResults/`r`n*.pfx`r`n*.pem`r`n.env`r`n.env.*"

    if (-not $SkipValidation) {
        Invoke-Checked dotnet @('restore',$solution)
        Invoke-Checked dotnet @('build',$solution,'-c','Release','--no-restore')
        Invoke-Checked dotnet @('test',$solution,'-c','Release','--no-build','--logger','trx','--results-directory','TestResults')
        Invoke-Checked dotnet @('publish',$web,'-c','Release','--no-build','-o','artifacts/publish')
    } else {
        Write-Warning 'Validation skipped: run restore, build, test and publish before use.'
    }
    if (-not $SkipGit) {
        Invoke-Checked git @('init','-b','main')
    }
    Write-Host "`nCreated: $projectRoot" -ForegroundColor Green
    Write-Host "Open with: code `"$projectRoot`""
    Write-Host "Run: dotnet run --project `"$web`""
    Write-Host 'Codex prompt: Use $haenllc-website to implement the approved Bootstrap website with photos.'
    Write-Host 'Nothing deployed; draft noindex is enabled.'
} catch {
    Write-Warning "Project creation did not complete. Partial files remain at $projectRoot for inspection. Do not deploy this folder until validation succeeds."
    throw
} finally {
    Pop-Location
}
