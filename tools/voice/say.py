# Placeholder voice lines (synthetic speech).
#   python -I say.py <model dir> <out.wav> "text" [voice]
import sys, soundfile as sf
from kokoro_onnx import Kokoro
models, out, text = sys.argv[1:4]
voice = sys.argv[4] if len(sys.argv) > 4 else "am_michael"
k = Kokoro(f"{models}/kokoro-v1.0.int8.onnx", f"{models}/voices-v1.0.bin")
audio, rate = k.create(text, voice=voice, speed=0.92, lang="en-us")
sf.write(out, audio, rate)
print("VOICE OK seconds:", round(len(audio) / rate, 2))
