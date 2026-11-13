#!/usr/bin/env python3

import struct
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets" / "native_polyhedra"
TARGET_SIZE = 2.7


def read_binary_stl(path: Path) -> list[tuple[tuple[float, float, float], ...]]:
    data = path.read_bytes()
    if len(data) < 84:
        raise ValueError(f"Invalid STL: {path}")
    triangle_count = struct.unpack_from("<I", data, 80)[0]
    if 84 + triangle_count * 50 != len(data):
        raise ValueError(f"Only binary STL is supported: {path}")
    triangles = []
    offset = 84
    for _ in range(triangle_count):
        values = struct.unpack_from("<12fH", data, offset)
        triangles.append((
            values[3:6],
            values[6:9],
            values[9:12],
        ))
        offset += 50
    return triangles


def write_obj(path: Path, triangles) -> None:
    source_vertices = [vertex for triangle in triangles for vertex in triangle]
    minimum = [min(vertex[axis] for vertex in source_vertices) for axis in range(3)]
    maximum = [max(vertex[axis] for vertex in source_vertices) for axis in range(3)]
    center = [(minimum[axis] + maximum[axis]) * 0.5 for axis in range(3)]
    extent = max(maximum[axis] - minimum[axis] for axis in range(3))
    scale = TARGET_SIZE / extent if extent > 1e-9 else 1.0

    vertices: list[tuple[float, float, float]] = []
    vertex_ids: dict[tuple[float, float, float], int] = {}
    faces: list[tuple[int, int, int]] = []
    for triangle in triangles:
        face = []
        for vertex in triangle:
            normalized = tuple(
                round((vertex[axis] - center[axis]) * scale, 7)
                for axis in range(3)
            )
            if normalized not in vertex_ids:
                vertex_ids[normalized] = len(vertices) + 1
                vertices.append(normalized)
            face.append(vertex_ids[normalized])
        faces.append(tuple(face))

    lines = ["# Generated from MIT-licensed shapes2stl geometry."]
    lines.extend("v %.7f %.7f %.7f" % vertex for vertex in vertices)
    lines.extend("f %d %d %d" % face for face in faces)
    path.write_text("\n".join(lines) + "\n", encoding="ascii")


def main() -> int:
    count = 0
    for source in sorted(ASSETS.glob("*.stl")):
        write_obj(source.with_suffix(".obj"), read_binary_stl(source))
        count += 1
    print(f"Converted {count} STL meshes to normalized OBJ resources")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
