namespace OneEyeGod.Voice;

/// <summary>
/// The character's robot voice, made in our own code: a deep metallic warp over whichever voice is speaking
/// (Gemini Live, the offline voice, or Windows' own), so the character sounds the same on every path.
/// Two short comb reflections give the metal-chassis ring, an octave-down layer gives the chest-deep weight,
/// and soft saturation adds the rasp. Amount 0 is the plain voice; normal mode runs it clear and deep,
/// DEVIL EYE high mode runs it heavier. It is a style, not a copy of any film voice.
/// Stateful across chunks, so streamed speech has no seams. One instance per conversation.
/// </summary>
public sealed class RobotVoice
{
    const int Rate = Speaker.Rate;
    readonly float[] _comb1 = new float[Rate * 85 / 10000];   // 8.5 ms, the vocal tract reflection
    readonly float[] _comb2 = new float[Rate * 132 / 10000];  // 13.2 ms, the chassis reflection
    int _at1, _at2;
    float _low, _subLow, _subSign = 1, _was;

    /// <param name="amount">0 plain, about .55 clear and deep for normal mode, about .95 heavy for DEVIL EYE.</param>
    public float[] Process(float[] samples, float amount)
    {
        if (amount <= .01f || samples.Length == 0) return samples;
        var o = new float[samples.Length];
        float fb = .30f + .22f * amount;
        for (int i = 0; i < samples.Length; i++)
        {
            float x = samples[i];
            _low += (x - _low) * .55f;                                   // tame the top so the metal does not hiss
            float c1 = _comb1[_at1]; _comb1[_at1] = _low + c1 * fb; _at1 = (_at1 + 1) % _comb1.Length;
            float c2 = _comb2[_at2]; _comb2[_at2] = _low + c2 * fb * .82f; _at2 = (_at2 + 1) % _comb2.Length;
            if (_was <= 0 && x > 0) _subSign = -_subSign;                 // octave-down layer, flipped on each cycle
            _was = x;
            _subLow += (Math.Abs(x) * _subSign - _subLow) * .10f;
            float wet = _low * .78f + (c1 + c2) * .30f * amount + _subLow * .85f * amount;
            float y = MathF.Tanh(wet * (1.15f + .55f * amount));         // soft saturation: the rasp, never clipping hard
            o[i] = Math.Clamp(x * (1 - amount * .72f) + y * amount * .95f, -1, 1);
        }
        return o;
    }
}
