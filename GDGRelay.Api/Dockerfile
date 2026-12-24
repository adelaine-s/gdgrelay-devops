FROM --platform=$BUILDPLATFORM mcr.microsoft.com/dotnet/sdk:8.0 AS build

WORKDIR /src

COPY GDGRelay.Api/GDGRelay.Api.csproj GDGRelay.Api/
RUN dotnet restore GDGRelay.Api/GDGRelay.Api.csproj

COPY GDGRelay.Api/ GDGRelay.Api/
RUN dotnet publish GDGRelay.Api/GDGRelay.Api.csproj -c Release --no-restore -o /app 

FROM mcr.microsoft.com/dotnet/aspnet:8.0 AS runtime

WORKDIR /app
COPY --from=build /app .

USER 1654
EXPOSE 8080

ENTRYPOINT ["dotnet", "GDGRelay.Api.dll"]
