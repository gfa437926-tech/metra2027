FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY backend/Metra.ConnectionManager/Metra.ConnectionManager.csproj ./Metra.ConnectionManager/
RUN dotnet restore ./Metra.ConnectionManager/Metra.ConnectionManager.csproj
COPY backend/Metra.ConnectionManager/ ./Metra.ConnectionManager/
RUN dotnet publish ./Metra.ConnectionManager/Metra.ConnectionManager.csproj -c Release -o /out --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS runtime
WORKDIR /app
ENV ASPNETCORE_HTTP_PORTS=8080
EXPOSE 8080
COPY --from=build /out .
USER $APP_UID
ENTRYPOINT ["dotnet", "Metra.ConnectionManager.dll"]
