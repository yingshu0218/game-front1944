"""Leave room for interpolation between PCM samples in the combat bank."""
import numpy as np
from scipy import signal

# Use one gain per clip so the original decay and quieter details survive.
CEILING = 10 ** (-1.6 / 20)


def true_peak(samples):
    return np.max(np.abs(signal.resample_poly(samples, 4, 1)))


def finish(samples, rate):
    audio = samples.astype(np.float64) / 32768
    if np.max(np.abs(np.diff(audio))) > 1.0:
        # Tame the near-Nyquist spikes in debris, cracks and blast attacks.
        sos = signal.butter(3, 8200, fs=rate, output='sos')
        audio = signal.sosfilt(sos, audio)
    if abs(audio[0]) > .001 or abs(audio[-1]) > .001:
        length = round(rate * .001)
        ramp = np.sin(np.linspace(0, np.pi / 2, length)) ** 2
        audio[:length] *= ramp
        audio[-length:] *= ramp[::-1]
    peak = true_peak(audio)
    if peak > CEILING:
        audio *= CEILING / peak
    return np.rint(audio * 32768).astype('<i2')
