FROM --platform=$BUILDPLATFORM mcr.microsoft.com/dotnet/sdk:8.0 AS build

WORKDIR /src

#restor so this layer is cached until the packages change
COPY GDGRelay.Web/GDGRelay.Web.csproj GDGRelay.Web/
RUN dotnet restore GDGRelay.Web/GDGRelay.Web.csproj

COPY GDGRelay.Web/ GDGRelay.Web/
RUN dotnet publish GDGRelay.Web/GDGRelay.Web.csproj -c Release --no-restore -o /app 

FROM mcr.microsoft.com/dotnet/aspnet:8.0 AS runtime

WORKDIR /app
COPY --from=build /app .

#1654 is the non-root "app" user built into .NET 8 images
USER 1654
EXPOSE 8080

ENTRYPOINT ["dotnet", "GDGRelay.Web.dll"]
