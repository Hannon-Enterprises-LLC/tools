$ErrorActionPreference = "Stop"

$SolutionName = "CqrsMediatorDemo"

# Create solution directory
New-Item -ItemType Directory `
    -Path $SolutionName -Force | Out-Null

Set-Location $SolutionName

# Create solution
dotnet new sln -n $SolutionName

# Create .NET 10 projects
dotnet new webapi -n Cqrs.Api -f net10.0 --use-controllers
dotnet new classlib -n Cqrs.Application -f net10.0
dotnet new xunit -n Cqrs.Tests -f net10.0

# Add projects to solution
dotnet sln add Cqrs.Api
dotnet sln add Cqrs.Application
dotnet sln add Cqrs.Tests

# Add project references
dotnet add Cqrs.Api reference Cqrs.Application
dotnet add Cqrs.Tests reference Cqrs.Application
dotnet add Cqrs.Tests reference Cqrs.Api

# CQRS and Mediator
dotnet add Cqrs.Application package MediatR

# OpenAPI and Swagger UI
dotnet add Cqrs.Api package Microsoft.AspNetCore.OpenApi `
    --version "10.0.*"

dotnet add Cqrs.Api package Swashbuckle.AspNetCore.SwaggerUI

# Unit testing
dotnet add Cqrs.Tests package Moq

# Dependency injection and logging
dotnet add Cqrs.Tests package Microsoft.Extensions.DependencyInjection `
    --version "10.0.*"

dotnet add Cqrs.Tests package Microsoft.Extensions.Logging `
    --version "10.0.*"

# ASP.NET Core integration testing
dotnet add Cqrs.Tests package Microsoft.AspNetCore.Mvc.Testing `
    --version "10.0.*"

# Create application folders
$Folders = @(
    "Cqrs.Api/Controllers"
    "Cqrs.Api/Contracts"
    "Cqrs.Api/Extensions"
    "Cqrs.Application/Commands"
    "Cqrs.Application/Queries"
    "Cqrs.Application/Models"
    "Cqrs.Application/Interfaces"
    "Cqrs.Application/Repositories"
    "Cqrs.Application/Behaviors"
    "Cqrs.Tests/UnitTests"
    "Cqrs.Tests/IntegrationTests"
    "Cqrs.Tests/Fixtures"
    "docs"
)

foreach ($Folder in $Folders) {
    New-Item -ItemType Directory `
        -Path $Folder -Force | Out-Null
}

# Remove unused class library template
Remove-Item "Cqrs.Application/Class1.cs" `
    -ErrorAction SilentlyContinue

# Restore dependencies
dotnet restore

# Build solution
dotnet build

# Execute tests
dotnet test

Write-Host "Solution created successfully." `
    -ForegroundColor Green

# Open VS Code
code .