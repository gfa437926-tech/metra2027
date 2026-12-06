using System.Text.Json;
using Metra.Api.Features.Observations;
using Xunit;

namespace Metra.Api.Tests.Features.Observations;

public sealed class ObservationSubmissionRequestGuardTests
{
    private static ObservationSubmissionRequest ValidRequest(
        string? key = "req-001",
        string? type = "daily",
        DateTimeOffset? observedAt = null,
        string payload = "{\"tmax\":31.2}")
    {
        using var document = JsonDocument.Parse(payload);
        return new ObservationSubmissionRequest(
            key, type, observedAt ?? DateTimeOffset.Parse("2026-11-03T12:00:00Z"),
            document.RootElement.Clone(), false);
    }

    [Fact]
    public void Accepts_a_well_formed_submission()
        => Assert.Null(ObservationSubmissionRequestGuard.GetError(ValidRequest()));

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("   ")]
    [InlineData(" req-001")]
    [InlineData("req-001 ")]
    public void Rejects_missing_or_padded_idempotency_key(string? key)
        => Assert.Equal("invalid_idempotency_key",
            ObservationSubmissionRequestGuard.GetError(ValidRequest(key: key)));

    [Fact]
    public void Rejects_idempotency_keys_containing_control_characters()
    {
        var keys = new[]
        {
            "request" + (char)10 + "key",
            "request" + (char)13 + "key",
            "request" + (char)9 + "key"
        };

        foreach (var key in keys)
            Assert.Equal("invalid_idempotency_key",
                ObservationSubmissionRequestGuard.GetError(ValidRequest(key: key)));
    }

    [Fact]
    public void Accepts_idempotency_key_at_exactly_128_characters()
        => Assert.Null(ObservationSubmissionRequestGuard.GetError(
            ValidRequest(key: new string('x', 128))));

    [Fact]
    public void Rejects_idempotency_key_over_128_characters()
        => Assert.Equal("invalid_idempotency_key",
            ObservationSubmissionRequestGuard.GetError(ValidRequest(key: new string('x', 129))));

    [Theory]
    [InlineData("climate")]
    [InlineData("Hourly")]
    [InlineData("")]
    public void Rejects_unknown_observation_type(string? type)
        => Assert.Equal("invalid_observation_type",
            ObservationSubmissionRequestGuard.GetError(ValidRequest(type: type)));

    [Theory]
    [InlineData("[1,2,3]")]
    [InlineData("\"plain text\"")]
    [InlineData("null")]
    public void Rejects_non_object_payload(string payload)
        => Assert.Equal("invalid_observation_payload",
            ObservationSubmissionRequestGuard.GetError(ValidRequest(payload: payload)));

    [Fact]
    public void Rejects_payload_larger_than_64_kib()
    {
        var payload = JsonSerializer.Serialize(new { notes = new string('x', 66_000) });
        Assert.Equal("invalid_observation_payload",
            ObservationSubmissionRequestGuard.GetError(ValidRequest(payload: payload)));
    }

    [Fact]
    public void Accepts_payload_at_exactly_64_kib()
    {
        var payload = "{\"notes\":\"" + new string('x', 65_536 - 12) + "\"}";
        Assert.Equal(65_536, System.Text.Encoding.UTF8.GetByteCount(payload));
        Assert.Null(ObservationSubmissionRequestGuard.GetError(ValidRequest(payload: payload)));
    }

    [Fact]
    public void Rejects_payload_whose_utf8_size_exceeds_64_kib_even_when_character_count_does_not()
    {
        var payload = "{\"notes\":\"" + new string('é', 33_000) + "\"}";
        Assert.True(payload.Length < 65_536);
        Assert.True(System.Text.Encoding.UTF8.GetByteCount(payload) > 65_536);
        Assert.Equal("invalid_observation_payload",
            ObservationSubmissionRequestGuard.GetError(ValidRequest(payload: payload)));
    }

    [Fact]
    public void Rejects_missing_observation_time()
    {
        using var document = JsonDocument.Parse("{\"tmax\":31.2}");
        var request = new ObservationSubmissionRequest(
            "req-001", "daily", null, document.RootElement.Clone());
        Assert.Equal("invalid_observation_payload",
            ObservationSubmissionRequestGuard.GetError(request));
    }

    [Fact]
    public void Rejects_missing_request()
        => Assert.Equal("invalid_idempotency_key",
            ObservationSubmissionRequestGuard.GetError(null));
    [Theory]
    [InlineData("{\"value\":1,\"value\":2}")]
    [InlineData("{\"nested\":{\"value\":1,\"value\":2}}")]
    [InlineData("{\"items\":[{\"value\":1,\"value\":2}]}")]
    public void Rejects_duplicate_json_property_names_at_any_depth(string payload)
        => Assert.Equal("invalid_observation_payload",
            ObservationSubmissionRequestGuard.GetError(ValidRequest(payload: payload)));

    [Fact]
    public void Rejects_duplicate_property_names_that_use_json_unicode_escapes()
        => Assert.Equal("invalid_observation_payload",
            ObservationSubmissionRequestGuard.GetError(
                ValidRequest(payload: "{\\"value\\":1,\\"\\\\u0076alue\\":2}")));

    [Fact]
    public void Treats_property_names_as_case_sensitive_json_names()
        => Assert.Null(ObservationSubmissionRequestGuard.GetError(
            ValidRequest(payload: "{\\"value\\":1,\\"Value\\":2}")));
}

public sealed class ObservationDecisionRequestGuardBoundaryTests
{
    [Theory]
    [InlineData("approve", null)]
    [InlineData("approve", "reviewed")]
    [InlineData("return_for_correction", "missing required measurements")]
    public void Accepts_supported_decisions_with_valid_notes(string decision, string? note)
        => Assert.Null(ObservationDecisionRequestGuard.GetError(
            new ObservationDecisionRequest(decision, note)));

    [Fact]
    public void Rejects_missing_request()
        => Assert.Equal("invalid_observation_decision",
            ObservationDecisionRequestGuard.GetError(null));

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("reject")]
    [InlineData("APPROVE")]
    [InlineData(" approve")]
    public void Rejects_unsupported_decision(string? decision)
        => Assert.Equal("invalid_observation_decision",
            ObservationDecisionRequestGuard.GetError(
                new ObservationDecisionRequest(decision, null)));

    [Fact]
    public void Requires_a_reason_when_returning_for_correction()
    {
        Assert.Equal("decision_note_required",
            ObservationDecisionRequestGuard.GetError(
                new ObservationDecisionRequest("return_for_correction", null)));
        Assert.Equal("decision_note_required",
            ObservationDecisionRequestGuard.GetError(
                new ObservationDecisionRequest("return_for_correction", "  ")));
    }

    [Fact]
    public void Rejects_notes_over_2000_characters()
        => Assert.Equal("decision_note_too_long",
            ObservationDecisionRequestGuard.GetError(
                new ObservationDecisionRequest("approve", new string('x', 2001))));

    [Fact]
    public void Accepts_note_at_exactly_2000_characters()
        => Assert.Null(ObservationDecisionRequestGuard.GetError(
            new ObservationDecisionRequest("approve", new string('x', 2000))));

    [Theory]
    [InlineData(" reviewed")]
    [InlineData("reviewed ")]
    [InlineData("  reviewed  ")]
    public void Rejects_padded_notes(string note)
        => Assert.Equal("invalid_decision_note",
            ObservationDecisionRequestGuard.GetError(
                new ObservationDecisionRequest("approve", note)));
}
