"""Splits the moving parts of the guns into their own meshes for reload animations.

    python3 split_moving_parts.py

Reads export/Manual_5/{Revolver,Shotgun}.glb, writes export/Rigged/. Geometry, UVs and textures
are untouched, triangles only move to another mesh:
    Revolver_3  the cylinder drum       Shotgun_2  barrels with the fore-end
Needs numpy.
"""

import json
import struct
from pathlib import Path

import numpy as np

HERE = Path(__file__).parent / "export"
TYPES = {5126: "<f4", 5125: "<u4", 5123: "<u2"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}


def read(path):
    data = path.read_bytes()
    size = struct.unpack("<I", data[12:16])[0]
    return json.loads(data[20 : 20 + size]), data[28 + size :]


def array(doc, blob, index):
    a = doc["accessors"][index]
    start = doc["bufferViews"][a["bufferView"]].get("byteOffset", 0) + a.get("byteOffset", 0)
    n = WIDTH[a["type"]]
    return np.frombuffer(blob, TYPES[a["componentType"]], n * a["count"], start).reshape(-1, n)


def components(points, faces):
    _, same = np.unique(points.round(5), axis=0, return_inverse=True)
    label = np.arange(same.max() + 1)
    f = same.ravel()[faces]
    while True:
        low = label[f].min(1)
        before = label.copy()
        for k in range(3):
            np.minimum.at(label, f[:, k], low)
        if (before == label).all():
            return label[f[:, 0]]


def drum(points, faces):
    group = components(points, faces)
    for g in np.unique(group):
        p = points[faces[group == g]].reshape(-1, 3)
        # The widest closed piece round the chambers.
        if p[:, 0].max() > 0.08 and p[:, 0].min() < -0.08 and p[:, 2].min() > -0.1:
            return group == g
    raise SystemExit("cylinder not found")


def barrels(points, faces):
    group = components(points, faces)
    z = points[faces][:, :, 2]
    main = max(np.unique(group), key=lambda g: points[faces[group == g]][:, :, 2].max())
    # The fore-end is modelled in one piece with the stock: cut it at the front of the receiver.
    return (group == main) | (z.min(1) >= -0.315)


def split(name, part, new_name):
    doc, blob = read(HERE / "Manual_5" / f"{name}.glb")
    node = next(n for n in doc["nodes"] if n["name"] == f"{name}_1")
    prim = doc["meshes"][node["mesh"]]["primitives"][0]
    columns = {k: array(doc, blob, i) for k, i in prim["attributes"].items()}
    faces = array(doc, blob, prim["indices"]).reshape(-1, 3).astype(int)
    chosen = part(columns["POSITION"], faces)
    blob = bytearray(blob)

    def add(values, kind, target):
        while len(blob) % 4:
            blob.append(0)
        doc["bufferViews"].append(
            {"buffer": 0, "byteOffset": len(blob), "byteLength": values.nbytes, "target": target}
        )
        blob.extend(values.tobytes())
        doc["accessors"].append(
            {
                "bufferView": len(doc["bufferViews"]) - 1,
                "componentType": 5126 if values.dtype.kind == "f" else 5123,
                "count": len(values),
                "type": kind,
            }
        )
        return len(doc["accessors"]) - 1

    def primitive(selection):
        used, index = np.unique(selection, return_inverse=True)
        out = {"attributes": {}, "material": prim["material"]}
        for key, values in columns.items():
            out["attributes"][key] = add(values[used], f"VEC{values.shape[1]}", 34962)
        position = doc["accessors"][out["attributes"]["POSITION"]]
        position["min"] = columns["POSITION"][used].min(0).tolist()
        position["max"] = columns["POSITION"][used].max(0).tolist()
        out["indices"] = add(index.ravel().astype("<u2"), "SCALAR", 34963)
        return out

    doc["meshes"][node["mesh"]]["primitives"] = [primitive(faces[~chosen])]
    doc["meshes"].append({"name": new_name, "primitives": [primitive(faces[chosen])]})
    doc["nodes"].append({"name": new_name, "mesh": len(doc["meshes"]) - 1})
    doc["scenes"][0]["nodes"].append(len(doc["nodes"]) - 1)
    while len(blob) % 4:
        blob.append(0)
    doc["buffers"][0]["byteLength"] = len(blob)
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    out = HERE / "Rigged" / f"{name}.glb"
    out.parent.mkdir(exist_ok=True)
    out.write_bytes(
        struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(blob))
        + struct.pack("<I4s", len(head), b"JSON")
        + head
        + struct.pack("<I4s", len(blob), b"BIN\0")
        + blob
    )
    print(out.name, new_name, int(chosen.sum()), "of", len(faces), "triangles")


split("Revolver", drum, "Revolver_3")
split("Shotgun", barrels, "Shotgun_2")
