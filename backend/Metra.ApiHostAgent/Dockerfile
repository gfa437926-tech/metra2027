FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY backend/Metra.ApiHostAgent/Metra.ApiHostAgent.csproj backend/Metra.ApiHostAgent/
RUN dotnet restore backend/Metra.ApiHostAgent/Metra.ApiHostAgent.csproj
COPY backend/Metra.ApiHostAgent/ backend/Metra.ApiHostAgent/
RUN dotnet publish backend/Metra.ApiHostAgent/Metra.ApiHostAgent.csproj -c Release -o /app/publish --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /app/publish .
ENV ASPNETCORE_URLS=http://+:8080
EXPOSE 8080
USER $APP_UID
ENTRYPOINT ["dotnet", "Metra.ApiHostAgent.dll"]
