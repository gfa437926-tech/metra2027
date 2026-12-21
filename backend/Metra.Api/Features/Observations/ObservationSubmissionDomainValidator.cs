using System.Text.Json;
using Metra.Api.Domain.Observations;

namespace Metra.Api.Features.Observations;

/// <summary>
/// Revalidates submitted payloads on the server so clients cannot bypass the
/// existing validation routes by posting directly to the persistence endpoint.
/// This preserves the request/response contract and adds no database behavior.
/// </summary>
public static class ObservationSubmissionDomainValidator
{
    public static string? GetError(ObservationSubmissionRequest? request)
        => Validate(request).Count == 0 ? null : "invalid_observation_payload";

    public static IReadOnlyList<ValidationIssue> Validate(ObservationSubmissionRequest? request)
    {
        if (request?.Payload is not JsonElement payload ||
            payload.ValueKind != JsonValueKind.Object)
        {
            return [new("payload", "بيانات الرصد يجب أن تكون كائناً صالحاً.")];
        }

        // Server-side drafts may be incomplete; business validation is only
        // mandatory when the caller explicitly submits the observation.
        if (!request.Submit)
            return [];

        var values = new Dictionary<string, string?>(StringComparer.Ordinal);
        foreach (var property in payload.EnumerateObject())
            values[property.Name] = ToText(property.Value);

        var issues = request.ObservationType switch
        {
            "hourly" => HourlyObservationValidator.Validate(values).ToList(),
            "daily" => DailyObservationValidator.Validate(
                values, DailyObservationValidator.GetRequiredFields(values)).ToList(),
            "phenomenon" => ValidatePhenomenon(values),
            _ => [new ValidationIssue("observationType", "نوع الرصد غير مدعوم.")]
        };

        // Agreement is a real boolean acknowledgement, not merely a non-empty
        // string supplied by a caller bypassing the Flutter form.
        if (!HasTrueAgreement(payload) &&
            !issues.Any(issue => issue.Field == "responsibilityAgreement"))
        {
            issues.Add(new(
                "responsibilityAgreement",
                "يجب الإقرار بصحة بيانات الرصد."));
        }

        return issues;
    }

    private static List<ValidationIssue> ValidatePhenomenon(
        IReadOnlyDictionary<string, string?> values)
    {
        var request = new WeatherPhenomenonRequest(
            Get(values, "phenomenonType"),
            Get(values, "phenomenonDate"),
            Get(values, "startTime"),
            Get(values, "endTime"),
            Get(values, "generalNotes"));
        return WeatherPhenomenonValidator.Validate(request).ToList();
    }

    private static bool HasTrueAgreement(JsonElement payload)
        => payload.TryGetProperty("responsibilityAgreement", out var agreement) &&
           agreement.ValueKind == JsonValueKind.True;

    private static string? Get(IReadOnlyDictionary<string, string?> values, string key)
        => values.TryGetValue(key, out var value) ? value : null;

    private static string? ToText(JsonElement value)
        => value.ValueKind switch
        {
            JsonValueKind.String => value.GetString(),
            JsonValueKind.Number => value.GetRawText(),
            JsonValueKind.True => "true",
            JsonValueKind.False => "false",
            JsonValueKind.Null => null,
            _ => value.GetRawText()
        };
}
