# OpenAPI
dotnet add Cqrs.Api package Microsoft.AspNetCore.OpenApi `
    --version "10.0.*"

# Swagger UI
dotnet add Cqrs.Api package Swashbuckle.AspNetCore.SwaggerUI

# Integration testing
dotnet add Cqrs.Tests package Microsoft.AspNetCore.Mvc.Testing `
    --version "10.0.*"

# API project reference
dotnet add Cqrs.Tests reference Cqrs.Api

# Logging dependency
dotnet add Cqrs.Tests package Microsoft.Extensions.Logging `
    --version "10.0.*"

dotnet restore
dotnet build
dotnet test