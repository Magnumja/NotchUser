# Nusy — original tactile sound identity

Three original micro-percussion cues, synthesized from damped hollow modes and a tiny, filtered contact excitation. All share the same muted wooden/ceramic character. No external samples, spoken words, artificial voices, melody or continuous background audio.

| Asset | Gesture | Duration | True-peak estimate | First impact onset¹ |
| --- | --- | --- | --- | --- |
| nusy_call.wav | tum-tum | 0.57 s | −13.55 dBTP | 7.1 ms |
| nusy_success.wav | tum-tum-tim | 0.75 s | −13.56 dBTP | 7.9 ms |
| nusy_clarification.wav | tum… tum? | 0.70 s | −13.55 dBTP | 7.1 ms |

WAV linear PCM, **48 kHz, 24-bit, mono**. The centered mono source is fully compatible with speaker and headphone playback. Rounded transients, restrained upper modes, no sub-bass emphasis and only very short, quiet room reflections. Measured peaks leave over 10 dB of margin below the requested −3 dBTP ceiling.

¹ First waveform energy above 10% of the file's peak. This measures the asset; OS, device and Bluetooth playback latency are additional and are not guaranteed to be below 25 ms. Players are prepared ahead of interaction to reduce startup work.

`nusy_sound_identity.json` is the single timing source for the rendered files and native visual tap reactions. A new cue, mute or zero volume cancels remaining visual callbacks. Movement Off/Minimal and macOS Reduce Motion suppress tap gestures. Independent sound volume and mute remain available in Nusy settings.

Regenerate: `python3 Tools/make_nusy_sounds.py`.
Validate: `python3 Tests/test_nusy_sounds.py`.

True peaks are estimated with 4×, 64-tap windowed-sinc reconstruction. Native AVAudioFile decoding, exact format/duration, attack/tail, beat separation, peak ceiling, pulse replacement/cancellation and mute are checked by the tests. The estimation follows the oversampling approach described in [ITU-R BS.1770 Annex 2](https://www.itu.int/rec/R-REC-BS.1770/en); it is not a certified loudness-meter implementation.

Original procedural assets distributed under the repository license. No proprietary sounds or melodies were copied. Comfort and preference remain subjective: use the three preview buttons at your preferred volume.
