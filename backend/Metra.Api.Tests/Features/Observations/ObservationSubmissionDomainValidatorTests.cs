using System.Text.Json;
using Metra.Api.Features.Observations;
using Xunit;

namespace Metra.Api.Tests.Features.Observations;

public sealed class ObservationSubmissionDomainValidatorTests
{
    private static ObservationSubmissionRequest Request(
        string type, object payload, bool submit = true)
    {
        var json = JsonSerializer.Serialize(payload);
        using var document = JsonDocument.Parse(json);
        return new ObservationSubmissionRequest(
            "domain-validation-test",
            type,
            DateTimeOffset.Parse("2026-12-06T12:00:00Z"),
            document.RootElement.Clone(),
            submit);
    }

    private static Dictionary<string, object?> ValidHourly() => new()
    {
        ["currentDate"] = "2026-12-06",
        ["utcTime"] = "01",
        ["dryTemp"] = "+25.0",
        ["wetTemp"] = "+20.0",
        ["stationPressure"] = "1013.2",
        ["seaLevelPressure"] = "1013.2",
        ["windDirection"] = "18",
        ["windSpeed"] = "12",
        ["visibility"] = "050",
        ["totalCloudCover"] = "4",
        ["relativeHumidity"] = "065",
        ["dewPoint"] = "+18.5",
        ["cover12"] = "4",
        ["cover123"] = "5",
        ["responsibilityAgreement"] = true
    };

    private static Dictionary<string, object?> ValidDaily() => new()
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

    private static Dictionary<string, object?> ValidPhenomenon() => new()
    {
        ["phenomenonType"] = "مطر",
        ["phenomenonDate"] = "2026-12-06",
        ["startTime"] = "06:15",
        ["endTime"] = "07:45",
        ["generalNotes"] = "",
        ["responsibilityAgreement"] = true
    };

    [Theory]
    [InlineData("hourly")]
    [InlineData("daily")]
    [InlineData("phenomenon")]
    public void Accepts_complete_payloads_for_existing_observation_types(string type)
    {
        var payload = type switch
        {
            "hourly" => ValidHourly(),
            "daily" => ValidDaily(),
            _ => ValidPhenomenon()
        };

        Assert.Null(ObservationSubmissionDomainValidator.GetError(Request(type, payload)));
    }

    [Fact]
    public void Allows_incomplete_server_draft_until_explicit_submit()
    {
        var request = Request(
            "daily",
            new Dictionary<string, object?> { ["currentDate"] = "2026-12-06" },
            submit: false);

        Assert.Null(ObservationSubmissionDomainValidator.GetError(request));
    }

    [Fact]
    public void Rejects_direct_hourly_submit_without_required_date_or_agreement()
    {
        var payload = ValidHourly();
        payload.Remove("currentDate");
        payload["responsibilityAgreement"] = false;

        Assert.Equal(
            "invalid_observation_payload",
            ObservationSubmissionDomainValidator.GetError(Request("hourly", payload)));
    }

    [Fact]
    public void Rejects_direct_daily_submit_when_a_required_field_is_missing()
    {
        var payload = ValidDaily();
        payload.Remove("maxGustSpeed");

        Assert.Equal(
            "invalid_observation_payload",
            ObservationSubmissionDomainValidator.GetError(Request("daily", payload)));
    }

    [Theory]
    [InlineData("06utc")]
    [InlineData("18utc")]
    public void Accepts_synoptic_daily_bulletins_without_24_hour_only_fields(string reportType)
    {
        var payload = new Dictionary<string, object?>
        {
            ["reportType"] = reportType,
            ["currentDate"] = "2026-12-06",
            ["minTemp"] = "-05.3",
            ["maxTemp"] = "25.7",
            ["precipitation"] = "012.5",
            ["snowThickness"] = "015",
            ["responsibilityAgreement"] = true
        };

        Assert.Null(ObservationSubmissionDomainValidator.GetError(Request("daily", payload)));
    }

    [Fact]
    public void Resolves_legacy_06_utc_radio_field_without_requiring_24_hour_summary_fields()
    {
        var payload = new Dictionary<string, object?>
        {
            ["report06UTC"] = "06utc",
            ["currentDate"] = "2026-12-06",
            ["minTemp"] = "-05.3",
            ["maxTemp"] = "25.7",
            ["precipitation"] = "012.5",
            ["snowThickness"] = "015",
            ["responsibilityAgreement"] = true
        };

        Assert.Null(ObservationSubmissionDomainValidator.GetError(Request("daily", payload)));
    }

    [Fact]
    public void Unknown_daily_report_type_keeps_strict_24_hour_requirements()
    {
        var payload = new Dictionary<string, object?>
        {
            ["reportType"] = "unknown",
            ["currentDate"] = "2026-12-06",
            ["minTemp"] = "-05.3",
            ["maxTemp"] = "25.7",
            ["precipitation"] = "012.5",
            ["snowThickness"] = "015",
            ["responsibilityAgreement"] = true
        };

        Assert.Equal(
            "invalid_observation_payload",
            ObservationSubmissionDomainValidator.GetError(Request("daily", payload)));
    }

    [Fact]
    public void Rejects_phenomenon_submit_without_boolean_agreement()
    {
        var payload = ValidPhenomenon();
        payload["responsibilityAgreement"] = "true";

        Assert.Equal(
            "invalid_observation_payload",
            ObservationSubmissionDomainValidator.GetError(Request("phenomenon", payload)));
    }

    [Theory]
    [InlineData("true")]
    [InlineData("TRUE")]
    [InlineData(1)]
    [InlineData(null)]
    public void Rejects_non_boolean_responsibility_acknowledgement(object? acknowledgement)
    {
        var payload = ValidHourly();
        payload["responsibilityAgreement"] = acknowledgement;

        Assert.Equal(
            "invalid_observation_payload",
            ObservationSubmissionDomainValidator.GetError(Request("hourly", payload)));
    }

    [Fact]
    public void Rejects_empty_or_non_object_payload_for_draft_requests()
    {
        using var arrayDocument = JsonDocument.Parse("[]");
        using var nullDocument = JsonDocument.Parse("null");
        var arrayRequest = new ObservationSubmissionRequest(
            "draft-array", "hourly", DateTimeOffset.UtcNow,
            arrayDocument.RootElement.Clone(), Submit: false);
        var nullRequest = new ObservationSubmissionRequest(
            "draft-null", "hourly", DateTimeOffset.UtcNow,
            nullDocument.RootElement.Clone(), Submit: false);

        Assert.Equal(
            "invalid_observation_payload",
            ObservationSubmissionDomainValidator.GetError(arrayRequest));
        Assert.Equal(
            "invalid_observation_payload",
            ObservationSubmissionDomainValidator.GetError(nullRequest));
    }

}
