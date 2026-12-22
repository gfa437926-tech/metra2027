using System.Text.Json;
using Metra.Api.Features.Observations;
using Xunit;

namespace Metra.Api.Tests.Features.Observations;

public sealed class ObservationResubmissionRequestGuardTests
{
    private static readonly DateTimeOffset ObservedAt =
        DateTimeOffset.Parse("2026-12-06T12:00:00Z");

    private static Dictionary<string, object?> ValidDailyPayload() => new()
    {
        ["currentDate"] = "2026-12-06",
        ["minTemp"] = "-05.3",
        ["maxTemp"] = "25.7",
        ["precipitation"] = "012.5",
        ["snowThickness"] = "015",
        ["evaporation"] = "12.5",
        ["sunshineDuration"] = "08.5",
        ["sunshinePercentage"] = "075",
        ["maxGustSpeed"] = "36",
        ["maxGustDirection"] = "36",
        ["maxGustTime"] = "08.5",
        ["maxHumidity"] = "100",
        ["maxHumidityTime"] = "12.5",
        ["minHumidity"] = "99",
        ["minHumidityTime"] = "06.5",
        ["responsibilityAgreement"] = true
    };

    private static ObservationResubmissionRequest Request(
        string type = "daily",
        string? payload = null,
        DateTimeOffset? observedAt = null)
    {
        var json = payload ?? JsonSerializer.Serialize(ValidDailyPayload());
        using var document = JsonDocument.Parse(json);
        return new ObservationResubmissionRequest(
            type, observedAt ?? ObservedAt, document.RootElement.Clone());
    }

    [Fact]
    public void Accepts_a_complete_corrected_daily_observation()
        => Assert.Null(ObservationResubmissionRequestGuard.GetError(Request()));

    [Fact]
    public void Accepts_a_complete_corrected_hourly_observation()
    {
        using var document = JsonDocument.Parse("""
            {
              "currentDate":"2026-12-06",
              "responsibilityAgreement":true,
              "utcTime":"01",
              "dryTemp":"+25.0",
              "wetTemp":"+20.0",
              "stationPressure":"1013.2",
              "seaLevelPressure":"1013.2",
              "windDirection":"18",
              "windSpeed":"12",
              "visibility":"050",
              "totalCloudCover":"4",
              "relativeHumidity":"065",
              "dewPoint":"+18.5",
              "cover12":"4",
              "cover123":"5"
            }
            """);
        var request = new ObservationResubmissionRequest(
            "hourly", ObservedAt, document.RootElement.Clone());

        Assert.Null(ObservationResubmissionRequestGuard.GetError(request));
    }

    [Fact]
    public void Accepts_a_complete_corrected_phenomenon_observation()
    {
        using var document = JsonDocument.Parse("""
            {
              "phenomenonType":"مطر خفيف",
              "phenomenonDate":"2026-12-06",
              "startTime":"06:15:00",
              "endTime":"07:45:30",
              "generalNotes":"بلاغ مصحح",
              "responsibilityAgreement":true
            }
            """);
        var request = new ObservationResubmissionRequest(
            "phenomenon", ObservedAt, document.RootElement.Clone());

        Assert.Null(ObservationResubmissionRequestGuard.GetError(request));
    }

    [Fact]
    public void Rejects_a_missing_request()
        => Assert.Equal(
            "invalid_observation_payload",
            ObservationResubmissionRequestGuard.GetError(null));

    [Theory]
    [InlineData("forecast")]
    [InlineData("Hourly")]
    [InlineData("")]
    public void Rejects_unsupported_observation_type(string type)
        => Assert.Equal(
            "invalid_observation_type",
            ObservationResubmissionRequestGuard.GetError(Request(type: type)));

    [Fact]
    public void Rejects_a_missing_observation_time()
    {
        var valid = Request();
        var request = valid with { ObservedAt = null };
        Assert.Equal("invalid_observation_payload",
            ObservationResubmissionRequestGuard.GetError(request));
    }

    [Theory]
    [InlineData("[]")]
    [InlineData("null")]
    [InlineData("\"not-an-object\"")]
    public void Rejects_non_object_payloads(string payload)
        => Assert.Equal(
            "invalid_observation_payload",
            ObservationResubmissionRequestGuard.GetError(Request(payload: payload)));

    [Theory]
    [InlineData("{\"value\":1,\"value\":2}")]
    [InlineData("{\"nested\":{\"value\":1,\"value\":2}}")]
    public void Rejects_duplicate_json_properties(string payload)
        => Assert.Equal(
            "invalid_observation_payload",
            ObservationResubmissionRequestGuard.GetError(Request(payload: payload)));

    [Fact]
    public void Rejects_payloads_over_the_64_kib_utf8_limit()
    {
        var payload = JsonSerializer.Serialize(new
        {
            notes = new string('ا', 20_000)
        });
        Assert.Equal("invalid_observation_payload",
            ObservationResubmissionRequestGuard.GetError(Request(payload: payload)));
    }

    [Fact]
    public void Revalidates_the_corrected_payload_using_the_existing_daily_contract()
    {
        var invalid = ValidDailyPayload();
        invalid["maxTemp"] = "75.0";
        Assert.Equal(
            "invalid_observation_payload",
            ObservationResubmissionRequestGuard.GetError(
                Request(payload: JsonSerializer.Serialize(invalid))));
    }

    [Fact]
    public void Requires_the_original_boolean_responsibility_acknowledgement()
    {
        var invalid = ValidDailyPayload();
        invalid["responsibilityAgreement"] = "true";
        Assert.Equal(
            "invalid_observation_payload",
            ObservationResubmissionRequestGuard.GetError(
                Request(payload: JsonSerializer.Serialize(invalid))));
    }
}
