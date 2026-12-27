"""Reads Apple's programs and libraries (32-bit Mach-O): sections, exported symbols and Objective-C.

iOS keeps all system libraries in one file, the "dyld shared cache". Its libraries have the same
format as a program, but all addresses are for the complete file.
"""
import mmap
import struct
from functools import cached_property
from pathlib import PurePosixPath

SEGMENT, SYMBOLS_ELSEWHERE, REEXPORT, DYLD_INFO, DYLD_INFO_ONLY = 0x1, 0x2, 0x1F, 0x22, 0x80000022


class Memory:
    """The bytes of a file, by the address that they have in a running program."""

    def __init__(self, path, regions=None):
        with path.open("rb") as file:
            self.bytes = mmap.mmap(file.fileno(), 0, access=mmap.ACCESS_READ)
        self.regions = regions or []  # (address, size, offset in the file)

    def offset(self, address):
        for start, size, offset in self.regions:
            if start <= address < start + size:
                return address - start + offset
        return None

    def numbers(self, address, count):
        offset = self.offset(address)
        return struct.unpack_from(f"<{count}I", self.bytes, offset) if offset is not None else (0,) * count

    def text_at(self, offset):
        return self.bytes[offset:self.bytes.find(b"\0", offset)].decode("latin1")

    def text(self, address):
        offset = self.offset(address)
        return self.text_at(offset) if offset is not None else ""


class Image:
    """One program or library."""

    def __init__(self, memory, header):
        self.memory, self.header, self.sections, self.segments = memory, header, {}, []
        self.reexports, self.export_trie = [], (0, 0)
        count = struct.unpack_from("<I", memory.bytes, header + 16)[0]
        position = header + 28
        for _ in range(count):
            command, size = struct.unpack_from("<II", memory.bytes, position)
            if command == SEGMENT:
                self._read_segment(position)
            elif command & 0x7FFFFFFF == REEXPORT:
                self.reexports.append(memory.text_at(position + struct.unpack_from("<I", memory.bytes, position + 8)[0]))
            elif command in (DYLD_INFO, DYLD_INFO_ONLY):
                self.export_trie = struct.unpack_from("<II", memory.bytes, position + 40)
            position += size

    def _read_segment(self, position):
        data = self.memory.bytes
        name, address, _, offset, size = struct.unpack_from("<16s4I", data, position + 8)
        self.segments.append((address, size, self.header_offset(offset)))
        for index in range(struct.unpack_from("<I", data, position + 48)[0]):
            section, segment, start, length = struct.unpack_from("<16s16sII", data, position + 56 + 68 * index)
            self.sections[segment.rstrip(b"\0").decode(), section.rstrip(b"\0").decode()] = start, length

    def header_offset(self, offset):
        return offset + (self.header if not self.memory.regions else 0)

    def section(self, segment, name):
        """The bytes of a section, or empty."""
        start, size = self.sections.get((segment, name), (0, 0))
        offset = self.memory.offset(start)
        return self.memory.bytes[offset:offset + size] if size and offset is not None else b""

    def exports(self):
        """The names of the exported symbols. They are in a tree, and each branch has a part of a name."""
        start, size = self.export_trie
        tree, names, branches = self.memory.bytes[start:start + size], set(), [(0, b"")] if size else []
        while branches:
            position, name = branches.pop()
            length, position = _leb128(tree, position)
            if length:
                names.add(name.decode("latin1"))
            position += length
            for _ in range(tree[position]):
                end = tree.index(b"\0", position + 1)
                child, after = _leb128(tree, end + 1)
                branches.append((child, name + tree[position + 1:end]))
                position = after - 1
        return names

    # ---- Objective-C ----

    def _pointers(self, name):
        for segment in ("__DATA", "__OBJC_CONST"):
            if (segment, name) in self.sections:
                start, size = self.sections[segment, name]
                return self.memory.numbers(start, size // 4)
        return ()

    def _methods(self, address):
        if not address:
            return set()
        entry_size, count = self.memory.numbers(address, 2)
        entry_size &= 0xFFFC
        return {self.memory.text(self.memory.numbers(address + 8 + index * entry_size, 1)[0]) for index in range(count)}

    def classes(self):
        """{class name: {"-method", "+method"}}, without the methods of superclasses."""
        found = {}
        for address in self._pointers("__objc_classlist"):
            meta_class, _, _, _, details = self.memory.numbers(address, 5)
            details = self.memory.numbers(details & ~3, 6)
            meta_details = self.memory.numbers(self.memory.numbers(meta_class, 5)[4] & ~3, 6)
            found[self.memory.text(details[4])] = (
                {"-" + name for name in self._methods(details[5])} | {"+" + name for name in self._methods(meta_details[5])})
        return found

    def category_methods(self):
        """The methods that this image adds to any class."""
        found = set()
        for address in self._pointers("__objc_catlist"):
            _, _, instance_methods, class_methods = self.memory.numbers(address, 4)
            found |= {"-" + name for name in self._methods(instance_methods)}
            found |= {"+" + name for name in self._methods(class_methods)}
        return found

    def used_methods(self):
        """The names of all methods that the code calls."""
        return {self.memory.text(address) for address in self._pointers("__objc_selrefs")}

    def method_names(self):
        """All names of methods that the image has or uses."""
        return {name.decode("latin1") for name in self.section("__TEXT", "__objc_methname").split(b"\0") if name}


def _leb128(data, position):
    value = shift = 0
    while True:
        byte = data[position]
        position += 1
        value |= (byte & 127) << shift
        shift += 7
        if byte < 128:
            return value, position


def program(path):
    """Read a program or library that is a file."""
    memory = Memory(path)
    image = Image(memory, 0)
    memory.regions = image.segments
    return image


class SharedCache:
    """All libraries of the system."""

    def __init__(self, path):
        self.memory = Memory(path)
        data = self.memory.bytes
        regions, region_count, images, image_count = struct.unpack_from("<4I", data, 16)
        for index in range(region_count):
            address, size, offset = struct.unpack_from("<3Q", data, regions + 32 * index)
            self.memory.regions.append((address, size, offset))
        self.images = {}  # by path
        for index in range(image_count):
            address, _, _, name = struct.unpack_from("<3QI", data, images + 32 * index)
            self.images[self.memory.text_at(name)] = Image(self.memory, self.memory.offset(address))
        self._exports = {}

    def find(self, path):
        """The library with this path. /usr/lib/libz.1.dylib can be a link to libz.1.2.5.dylib."""
        if path in self.images:
            return self.images[path]
        name = PurePosixPath(path).name
        return next((image for other, image in self.images.items() if PurePosixPath(other).name == name), None)

    def exports(self, path):
        """What a program can import from a library. Some libraries give symbols of others."""
        if path not in self._exports:
            image = self.find(path)
            self._exports[path] = image.exports() if image else set()
            for other in image.reexports if image else ():
                self._exports[path] |= self.exports(other)
        return self._exports[path]

    @cached_property
    def classes(self):
        found = {}
        for image in self.images.values():
            for name, methods in image.classes().items():
                found.setdefault(name, set()).update(methods)
        return found

    @cached_property
    def category_methods(self):
        return set().union(*(image.category_methods() for image in self.images.values()))

    @cached_property
    def method_names(self):
        return set().union(*(image.method_names() for image in self.images.values()))
