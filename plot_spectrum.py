
import numpy as np
import matplotlib.pyplot as plt

# Sampling frequency
Fs = 400e6  # 400 MHz

# Read input and FIR output samples
# Handle unknown values (x)
data = np.genfromtxt(
    "fir_output.csv",
    delimiter=",",
    skip_header=1,
    dtype=float
)

# Ensure two-dimensional data
data = np.atleast_2d(data)

# Remove rows containing invalid samples (NaN)
data = data[np.all(np.isfinite(data), axis=1)]

print("Valid samples:", len(data))

# Separate input and output signals
noisy_signal = data[:, 0]
filtered_signal = data[:, 1]

# Remove initial pipeline settling samples
noisy_signal = noisy_signal[200:]
filtered_signal = filtered_signal[200:]


def calculate_fft(signal):

    # Remove DC component
    #signal = signal - np.mean(signal)

    # Apply Hann window
    window = np.hanning(len(signal))
    windowed_data = signal * window

    # Perform FFT
    N = len(signal)
    fft_result = np.fft.rfft(windowed_data)

    # Frequency axis
    freq = np.fft.rfftfreq(N, d=1/Fs)

    # Single-sided magnitude spectrum
    magnitude = 2 * np.abs(fft_result) / np.sum(window)

    # Convert to relative dB
    magnitude_db = 20 * np.log10(
        magnitude / np.max(magnitude) + 1e-12
    )

    return freq, magnitude_db


# Calculate input spectrum
freq_in, magnitude_in = calculate_fft(noisy_signal)

# Calculate output spectrum
freq_out, magnitude_out = calculate_fft(filtered_signal)


# Plot frequency spectrum
plt.figure(figsize=(12, 6))

plt.plot(
    freq_in / 1e6,
    magnitude_in,
    label="Input Signal",
    alpha=0.8
)

plt.plot(
    freq_out / 1e6,
    magnitude_out,
    label="Filtered Output",
    linewidth=1.5,
    linestyle=":"
)

plt.title("Bandpass FIR Output Frequency Spectrum")
plt.xlabel("Frequency (MHz)")
plt.ylabel("Magnitude (dB)")

plt.xlim(0, 250)
plt.ylim(-100, 5)

plt.grid(True)
plt.legend()
plt.tight_layout()

plt.savefig("fir_spectrum.png", dpi=300)
plt.show()

