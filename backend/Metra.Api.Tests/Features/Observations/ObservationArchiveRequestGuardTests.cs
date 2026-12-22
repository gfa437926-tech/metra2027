using Metra.Api.Features.Observations;
using Xunit;

namespace Metra.Api.Tests.Features.Observations;

public sealed class ObservationArchiveRequestGuardTests
{
    private static readonly Guid StationId =
        Guid.Parse("11111111-1111-4111-8111-111111111111");

    private static readonly DateTimeOffset FromUtc =
        new(2026, 1, 1, 0, 0, 0, TimeSpan.Zero);

    private static readonly DateTimeOffset ToUtc =
        new(2026, 1, 2, 0, 0, 0, TimeSpan.Zero);

    [Fact]
    public void Accepts_supported_station_archive_query()
    {
        Assert.Null(ObservationArchiveRequestGuard.GetListError(
            StationId, FromUtc, ToUtc, "hourly", 50, null));
    }

    [Fact]
    public void Allows_open_ended_range_and_all_supported_types()
    {
        Assert.Null(ObservationArchiveRequestGuard.GetListError(
            StationId, null, ToUtc, null, 100, null));
        Assert.Null(ObservationArchiveRequestGuard.GetListError(
            StationId, FromUtc, null, "daily", 10, null));
        Assert.Null(ObservationArchiveRequestGuard.GetListError(
            StationId, null, null, "phenomenon", 1, null));
    }

    [Fact]
    public void Rejects_empty_station_identifier()
    {
        Assert.Equal("invalid_station_id",
            ObservationArchiveRequestGuard.GetListError(
                Guid.Empty, null, null, null, 50, null));
    }

    [Theory]
    [InlineData(0)]
    [InlineData(-1)]
    [InlineData(101)]
    public void Rejects_invalid_page_size(int limit)
    {
        Assert.Equal("invalid_limit",
            ObservationArchiveRequestGuard.GetListError(
                StationId, null, null, null, limit, null));
    }

    [Theory]
    [InlineData("climate")]
    [InlineData("soil")]
    [InlineData("agricultural")]
    [InlineData("fieldclimate")]
    [InlineData("unexpected")]
    public void Rejects_types_not_present_in_the_local_observation_schema(string type)
    {
        Assert.Equal("invalid_observation_type",
            ObservationArchiveRequestGuard.GetListError(
                StationId, null, null, type, 50, null));
    }

    [Fact]
    public void Rejects_non_utc_bounds()
    {
        var localOffset = new DateTimeOffset(2026, 1, 1, 3, 0, 0,
            TimeSpan.FromHours(3));
        Assert.Equal("archive_bounds_must_be_utc",
            ObservationArchiveRequestGuard.GetListError(
                StationId, localOffset, ToUtc, null, 50, null));
    }

    [Fact]
    public void Rejects_empty_or_reversed_ranges()
    {
        Assert.Equal("invalid_archive_date_range",
            ObservationArchiveRequestGuard.GetListError(
                StationId, ToUtc, ToUtc, null, 50, null));
        Assert.Equal("invalid_archive_date_range",
            ObservationArchiveRequestGuard.GetListError(
                StationId, ToUtc, FromUtc, null, 50, null));
    }

    [Fact]
    public void Rejects_malformed_cursor()
    {
        Assert.Equal("invalid_archive_cursor",
            ObservationArchiveRequestGuard.GetListError(
                StationId, null, null, null, 50, "not-a-cursor"));
    }

    [Fact]
    public void Cursor_round_trips_utc_time_and_observation_identifier()
    {
        var time = new DateTime(2026, 11, 10, 18, 30, 0, DateTimeKind.Utc);
        var id = Guid.Parse("66666666-6666-4666-8666-666666666666");

        var encoded = ObservationArchiveCursor.Encode(time, id);

        Assert.True(ObservationArchiveCursor.TryDecode(encoded, out var decoded));
        Assert.Equal(time, decoded.ObservedAtUtc);
        Assert.Equal(id, decoded.Id);
    }

    [Fact]
    public void Cursor_rejects_tampered_payloads()
    {
        Assert.False(ObservationArchiveCursor.TryDecode("%%%", out _));
        Assert.False(ObservationArchiveCursor.TryDecode("", out _));
    }
}
