Set-Location "C:\Working\github\test_code_for_tech_interviews\CqrsMediatorDemo"

$ErrorActionPreference = "Stop"

function New-SourceFile {
    param(
        [string]$Path,
        [string]$Content
    )

    $Directory = Split-Path $Path -Parent

    New-Item -ItemType Directory `
        -Path $Directory -Force | Out-Null

    if (-not (Test-Path $Path)) {
        Set-Content -Path $Path `
            -Value $Content -Encoding utf8

        Write-Host "[CREATED] $Path" -ForegroundColor Green
    }
    else {
        Write-Host "[EXISTS] $Path" -ForegroundColor Yellow
    }
}

# Product model
New-SourceFile "Cqrs.Application/Models/Product.cs" @'
namespace Cqrs.Application.Models;

public sealed record Product(
    Guid Id,
    string Name,
    decimal Price,
    int Quantity);
'@

# Repository interface
New-SourceFile "Cqrs.Application/Interfaces/IProductRepository.cs" @'
using Cqrs.Application.Models;

namespace Cqrs.Application.Interfaces;

public interface IProductRepository
{
    Task AddAsync(
        Product product,
        CancellationToken cancellationToken);

    Task<Product?> GetByIdAsync(
        Guid id,
        CancellationToken cancellationToken);
}
'@

# Create product command
New-SourceFile "Cqrs.Application/Commands/CreateProductCommand.cs" @'
using MediatR;

namespace Cqrs.Application.Commands;

public sealed record CreateProductCommand(
    string Name,
    decimal Price,
    int Quantity) : IRequest<Guid>;
'@

# Create product command handler
New-SourceFile "Cqrs.Application/Commands/CreateProductCommandHandler.cs" @'
using MediatR;
using Cqrs.Application.Models;
using Cqrs.Application.Interfaces;

namespace Cqrs.Application.Commands;

public sealed class CreateProductCommandHandler
    : IRequestHandler<CreateProductCommand, Guid>
{
    private readonly IProductRepository _repository;

    public CreateProductCommandHandler(
        IProductRepository repository)
    {
        _repository = repository;
    }

    public async Task<Guid> Handle(
        CreateProductCommand request,
        CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(request.Name))
            throw new ArgumentException(
                "Product name is required.");

        if (request.Price <= 0)
            throw new ArgumentException(
                "Price must be greater than zero.");

        if (request.Quantity < 0)
            throw new ArgumentException(
                "Quantity cannot be negative.");

        var product = new Product(
            Guid.NewGuid(),
            request.Name,
            request.Price,
            request.Quantity);

        await _repository.AddAsync(
            product,
            cancellationToken);

        return product.Id;
    }
}
'@

# Get product query
New-SourceFile "Cqrs.Application/Queries/GetProductQuery.cs" @'
using MediatR;
using Cqrs.Application.Models;

namespace Cqrs.Application.Queries;

public sealed record GetProductQuery(
    Guid ProductId) : IRequest<Product?>;
'@

# Get product query handler
New-SourceFile "Cqrs.Application/Queries/GetProductQueryHandler.cs" @'
using MediatR;
using Cqrs.Application.Models;
using Cqrs.Application.Interfaces;

namespace Cqrs.Application.Queries;

public sealed class GetProductQueryHandler
    : IRequestHandler<GetProductQuery, Product?>
{
    private readonly IProductRepository _repository;

    public GetProductQueryHandler(
        IProductRepository repository)
    {
        _repository = repository;
    }

    public Task<Product?> Handle(
        GetProductQuery request,
        CancellationToken cancellationToken)
    {
        return _repository.GetByIdAsync(
            request.ProductId,
            cancellationToken);
    }
}
'@

# In-memory repository
New-SourceFile "Cqrs.Application/Repositories/InMemoryProductRepository.cs" @'
using System.Collections.Concurrent;
using Cqrs.Application.Models;
using Cqrs.Application.Interfaces;

namespace Cqrs.Application.Repositories;

public sealed class InMemoryProductRepository
    : IProductRepository
{
    private readonly ConcurrentDictionary<Guid, Product>
        _products = new();

    public Task AddAsync(
        Product product,
        CancellationToken cancellationToken)
    {
        cancellationToken.ThrowIfCancellationRequested();

        if (!_products.TryAdd(product.Id, product))
        {
            throw new InvalidOperationException(
                "Product already exists.");
        }

        return Task.CompletedTask;
    }

    public Task<Product?> GetByIdAsync(
        Guid id,
        CancellationToken cancellationToken)
    {
        cancellationToken.ThrowIfCancellationRequested();

        _products.TryGetValue(id, out var product);

        return Task.FromResult(product);
    }
}
'@

Write-Host "`nBuilding Application..." -ForegroundColor Cyan

dotnet build Cqrs.Application/Cqrs.Application.csproj

if ($LASTEXITCODE -ne 0) {
    throw "Application build failed."
}

Write-Host "`nBuilding API..." -ForegroundColor Cyan

dotnet build Cqrs.Api/Cqrs.Api.csproj

if ($LASTEXITCODE -ne 0) {
    throw "API build failed."
}

Write-Host "`nBuild completed successfully." `
    -ForegroundColor Green
