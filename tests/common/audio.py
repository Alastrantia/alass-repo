"""Makes audio files in the format of YouTube: AAC packets in a fragmented MP4.

`afconvert`, which each Mac has, encodes a short piece of music. This file repeats its packets to get
a song of the wanted length, and puts them into MP4 boxes. A box is: size, type, content.
"""
import struct
import subprocess
import tempfile
import wave
from functools import lru_cache
from pathlib import Path

import numpy

RATE = 44100
FRAMES_PER_PACKET = 1024
PACKETS_PER_SEGMENT = 430  # approximately 10 s


def _music():
    """16 seconds of a slow chord sequence with a beat, so that the level meters move."""
    beat = 0.5
    time = numpy.arange(int(RATE * 32 * beat)) / RATE
    chords = [(220, 261.63, 329.63), (174.61, 220, 261.63), (261.63, 329.63, 392), (196, 246.94, 293.66)]
    left, right = numpy.zeros_like(time), numpy.zeros_like(time)
    for index in range(32):
        start = int(index * beat * RATE)
        part = numpy.arange(int(beat * RATE)) / RATE
        end = start + len(part)
        for voice, tone in enumerate(chords[index // 8]):
            note = numpy.sin(2 * numpy.pi * tone * part) * numpy.exp(-part * 2.5) * .16
            left[start:end] += note * (1 - voice * .3)
            right[start:end] += note * (.4 + voice * .3)
        kick = numpy.sin(2 * numpy.pi * 55 * part) * numpy.exp(-part * 14) * (.55 if index % 2 == 0 else .2)
        left[start:end] += kick
        right[start:end] += kick
    return numpy.stack([left, right], 1)


@lru_cache
def _packets():
    """The AAC packets of the music."""
    with tempfile.TemporaryDirectory() as folder:
        source, target = Path(folder, "music.wav"), Path(folder, "music.aac")
        with wave.open(str(source), "wb") as file:
            file.setparams((2, 2, RATE, 0, "NONE", ""))
            file.writeframes((_music() * 32000).astype("<i2").tobytes())
        subprocess.run(["afconvert", "-f", "adts", "-d", "aac", "-b", "64000", source, target], check=True)
        data = target.read_bytes()
    packets, position = [], 0
    while position < len(data):  # each packet has a header of 7 bytes, with its size in 13 bits
        size = (data[position + 3] & 3) << 11 | data[position + 4] << 3 | data[position + 5] >> 5
        packets.append(data[position + 7:position + size])
        position += size
    return packets[2:-1]  # without the quiet start and the short end


def box(kind, *content):
    body = b"".join(content)
    return struct.pack(">I4s", len(body) + 8, kind) + body


def _movie_box():
    config = struct.pack(">H", 2 << 11 | 4 << 7 | 2 << 3)  # AAC-LC, 44100 Hz, 2 channels
    decoder = b"\x04" + bytes([13 + 2 + len(config)]) + b"\x40\x15" + bytes(11) + b"\x05" + bytes([len(config)]) + config
    descriptor = b"\x03" + bytes([3 + len(decoder) + 3]) + b"\x00\x01\x00" + decoder + b"\x06\x01\x02"
    entry = box(b"mp4a", bytes(6), struct.pack(">H", 1), bytes(8), struct.pack(">HHHHI", 2, 16, 0, 0, RATE << 16),
                box(b"esds", bytes(4), descriptor))
    header = box(b"mdhd", struct.pack(">IIIIIHH", 0, 0, 0, RATE, 0, 0x55C4, 0))
    table = box(b"stbl", box(b"stsd", struct.pack(">II", 0, 1), entry))
    return box(b"moov", box(b"trak", box(b"mdia", header, box(b"minf", table))))


def _segment(number, packets):
    sizes = b"".join(struct.pack(">I", len(packet)) for packet in packets)

    def fragment(data_offset):
        run = box(b"trun", struct.pack(">III", 0x000201, len(packets), data_offset), sizes)
        track = box(b"traf", box(b"tfhd", struct.pack(">II", 0x020000, 1)), run)
        return box(b"moof", box(b"mfhd", struct.pack(">II", 0, number)), track)

    size = len(fragment(0))
    return fragment(size + 8) + box(b"mdat", *packets)


@lru_cache(maxsize=16)
def song(seconds):
    """A complete file with approximately this length."""
    source, count = _packets(), int(seconds * RATE / FRAMES_PER_PACKET)
    packets = [source[i % len(source)] for i in range(count)]
    groups = [packets[i:i + PACKETS_PER_SEGMENT] for i in range(0, count, PACKETS_PER_SEGMENT)]
    segments = [_segment(number, group) for number, group in enumerate(groups, 1)]
    rows = b"".join(struct.pack(">III", len(segment), len(group) * FRAMES_PER_PACKET, 0x90000000)
                    for segment, group in zip(segments, groups))
    index = box(b"sidx", struct.pack(">IIIIIHH", 0, 1, RATE, 0, 0, 0, len(segments)), rows)
    return box(b"ftyp", b"dash", bytes(4), b"iso6mp41") + _movie_box() + index + b"".join(segments)
