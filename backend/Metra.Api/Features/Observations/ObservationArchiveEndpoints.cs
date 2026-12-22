using System.Globalization;
using System.Security.Claims;
using System.Text;
using Metra.Api.Security;

namespace Metra.Api.Features.Observations;

public sealed record ObservationArchiveItemDto(
    string Id,
    string StationId,
    string ObservationType,
    DateTime ObservedAtUtc,
    DateTime CreatedAtUtc,
    string SourceSystem,
    string SourceTable,
    string SourceRecordId,
    System.Text.Json.JsonElement Payload);

public sealed record ObservationArchivePageDto(
    IReadOnlyList<ObservationArchiveItemDto> Items,
    bool HasMore,
    string? NextCursor);

public sealed record ObservationArchiveReadResult<T>(bool Succeeded, T? Value)
{
    public static ObservationArchiveReadResult<T> Success(T? value) => new(true, value);
    public static ObservationArchiveReadResult<T> Unavailable() => new(false, default);
}

public interface IObservationArchiveService
{
    bool IsConfigured { get; }

    Task<ObservationArchiveReadResult<ObservationArchivePageDto>> ListAsync(
        Guid actorUserId,
        Guid stationId,
        DateTimeOffset? fromUtc,
        DateTimeOffset? toUtc,
        string? observationType,
        int limit,
        string? cursor,
        CancellationToken cancellationToken);

    Task<ObservationArchiveReadResult<ObservationArchiveItemDto>> GetAsync(
        Guid actorUserId,
        Guid stationId,
        Guid observationId,
        CancellationToken cancellationToken);
}

public static class ObservationArchiveRequestGuard
{
    public static string? GetListError(
        Guid stationId,
        DateTimeOffset? fromUtc,
        DateTimeOffset? toUtc,
        string? observationType,
        int limit,
        string? cursor)
    {
        if (stationId == Guid.Empty) return "invalid_station_id";
        if (limit is < 1 or > 100) return "invalid_limit";
        if (observationType is not null and not ("hourly" or "daily" or "phenomenon"))
            return "invalid_observation_type";
        if ((fromUtc is not null && fromUtc.Value.Offset != TimeSpan.Zero) ||
            (toUtc is not null && toUtc.Value.Offset != TimeSpan.Zero))
            return "archive_bounds_must_be_utc";
        if (fromUtc is not null && toUtc is not null && fromUtc >= toUtc)
            return "invalid_archive_date_range";
        if (cursor is not null &&
            (cursor.Length is < 1 or > 256 ||
             !ObservationArchiveCursor.TryDecode(cursor, out _)))
            return "invalid_archive_cursor";
        return null;
    }
}

public readonly record struct ObservationArchiveCursorValue(DateTime ObservedAtUtc, Guid Id);

public static class ObservationArchiveCursor
{
    public static string Encode(DateTime observedAtUtc, Guid id)
    {
        var utc = observedAtUtc.Kind == DateTimeKind.Utc
            ? observedAtUtc
            : observedAtUtc.ToUniversalTime();
        var value = string.Create(
            CultureInfo.InvariantCulture,
            $"{utc.Ticks}:{id:N}");
        return Convert.ToBase64String(Encoding.UTF8.GetBytes(value))
            .TrimEnd('=').Replace('+', '-').Replace('/', '_');
    }

    public static bool TryDecode(string value, out ObservationArchiveCursorValue cursor)
    {
        cursor = default;
        if (string.IsNullOrWhiteSpace(value) || value.Length > 256)
            return false;

        try
        {
            var base64 = value.Replace('-', '+').Replace('_', '/');
            base64 += new string('=', (4 - base64.Length % 4) % 4);
            var decoded = Encoding.UTF8.GetString(Convert.FromBase64String(base64));
            var separator = decoded.IndexOf(':');
            if (separator <= 0 || separator == decoded.Length - 1 ||
                !long.TryParse(decoded[..separator], NumberStyles.None,
                    CultureInfo.InvariantCulture, out var ticks) ||
                ticks < DateTime.MinValue.Ticks || ticks > DateTime.MaxValue.Ticks ||
                !Guid.TryParseExact(decoded[(separator + 1)..], "N", out var id) ||
                id == Guid.Empty)
                return false;

            cursor = new ObservationArchiveCursorValue(
                new DateTime(ticks, DateTimeKind.Utc), id);
            return true;
        }
        catch (FormatException)
        {
            return false;
        }
    }
}

public static class ObservationArchiveEndpoints
{
    public static IEndpointRouteBuilder MapObservationArchiveEndpoints(
        this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet(
            "/api/v1/stations/{stationId:guid}/observation-archive",
            async (
                Guid stationId,
                DateTimeOffset? fromUtc,
                DateTimeOffset? toUtc,
                string? observationType,
                int? limit,
                string? cursor,
                HttpContext http,
                IObservationArchiveService archive,
                CancellationToken cancellationToken) =>
            {
                if (!Guid.TryParse(http.User.FindFirstValue("sub"), out var actorUserId))
                    return Results.Unauthorized();

                var take = limit ?? 50;
                var validationError = ObservationArchiveRequestGuard.GetListError(
                    stationId, fromUtc, toUtc, observationType, take, cursor);
                if (validationError is not null)
                    return Results.BadRequest(new { error = validationError });

                if (!archive.IsConfigured)
                    return Results.Problem(
                        title: "Observation archive unavailable",
                        statusCode: StatusCodes.Status503ServiceUnavailable);

                var result = await archive.ListAsync(
                    actorUserId, stationId, fromUtc, toUtc, observationType, take, cursor,
                    cancellationToken);
                if (!result.Succeeded || result.Value is null)
                    return Results.Problem(
                        title: "Observation archive read failed",
                        statusCode: StatusCodes.Status503ServiceUnavailable);

                return Results.Ok(result.Value);
            })
            .RequireStationPermission("observation.review")
            .WithTags("Observations")
            .WithName("GetStationObservationArchive");

        endpoints.MapGet(
            "/api/v1/stations/{stationId:guid}/observation-archive/{observationId:guid}",
            async (
                Guid stationId,
                Guid observationId,
                HttpContext http,
                IObservationArchiveService archive,
                CancellationToken cancellationToken) =>
            {
                if (!Guid.TryParse(http.User.FindFirstValue("sub"), out var actorUserId))
                    return Results.Unauthorized();

                if (stationId == Guid.Empty || observationId == Guid.Empty)
                    return Results.BadRequest(new { error = "invalid_archive_identifier" });

                if (!archive.IsConfigured)
                    return Results.Problem(
                        title: "Observation archive unavailable",
                        statusCode: StatusCodes.Status503ServiceUnavailable);

                var result = await archive.GetAsync(actorUserId, stationId, observationId, cancellationToken);
                if (!result.Succeeded)
                    return Results.Problem(
                        title: "Observation archive read failed",
                        statusCode: StatusCodes.Status503ServiceUnavailable);
                if (result.Value is null)
                    return Results.NotFound();

                return Results.Ok(result.Value);
            })
            .RequireStationPermission("observation.review")
            .WithTags("Observations")
            .WithName("GetStationObservationArchiveItem");

        return endpoints;
    }
}
