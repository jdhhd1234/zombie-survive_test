"""Check delivered GLBs and sample their actions in fresh Blender scenes."""

import argparse
import json
from pathlib import Path
import struct
import subprocess
import sys

import bpy
import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_soldiers import BONES, LIMITS, MODELS, SKILLS
from soldier_motion import CLIPS, FPS


class GLB:
    def __init__(self, path):
        self.path = path
        raw = path.read_bytes()
        magic, version, length, size, kind = struct.unpack_from("<4sIII4s", raw)
        assert (magic, version, length, kind) == (b"glTF", 2, len(raw), b"JSON")
        self.doc = json.loads(raw[20:20+size])
        self.buffer = memoryview(raw)[28+size:]

    def data(self, i):
        acc = self.doc["accessors"][i]
        view = self.doc["bufferViews"][acc["bufferView"]]
        width = {"SCALAR": 1, "VEC3": 3, "VEC4": 4, "MAT4": 16}[acc["type"]]
        dtype = np.dtype({5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
                         [acc["componentType"]])
        step = width*dtype.itemsize
        offset = view.get("byteOffset", 0)+acc.get("byteOffset", 0)
        data = np.ndarray((acc["count"], width), dtype=dtype, buffer=self.buffer,
                          offset=offset, strides=(view.get("byteStride", step), dtype.itemsize))
        if acc.get("normalized"):
            return data.astype(float)/np.iinfo(dtype).max
        return data

    def hierarchy(self):
        nodes = self.doc["nodes"]
        parents = {child: n["name"] for n in nodes for child in n.get("children", [])}
        return [(nodes[j]["name"], parents[j]) for j in self.doc["skins"][0]["joints"]]

    def verify(self, lod, baseline, same_unit, unit):
        d = self.doc
        skin, = d["skins"]
        mesh, = d["meshes"]
        prim, = mesh["primitives"]
        assert len(d["materials"]) == len(d["images"]) == 1
        assert len(d["nodes"]) == len(BONES)+2
        assert sum("mesh" in n and n.get("skin") == 0 for n in d["nodes"]) == 1
        assert self.hierarchy() == baseline
        inv_bind = self.data(skin["inverseBindMatrices"])
        assert np.allclose(inv_bind, same_unit, atol=1e-7)
        attrs = prim["attributes"]
        assert {k for k in attrs if k.startswith(("JOINTS_", "WEIGHTS_"))} == {"JOINTS_0", "WEIGHTS_0"}
        weights = self.data(attrs["WEIGHTS_0"])
        assert (self.data(attrs["JOINTS_0"]) < len(BONES)).all() and (weights >= 0).all()
        n = (weights > 1e-6).sum(axis=1)
        assert n.min() == 1 and n.max() <= (1 if lod >= 2 else 2)
        assert np.allclose(weights.sum(axis=1), 1, atol=1e-6)
        assert prim.get("mode", 4) == 4 and prim["material"] == 0
        tris = self.data(prim["indices"]).reshape(-1, 3)
        assert len(tris) <= LIMITS[lod]
        pos = self.data(attrs["POSITION"])
        vertices = pos[tris]
        area2 = np.linalg.norm(np.cross(vertices[:, 1]-vertices[:, 0],
                                       vertices[:, 2]-vertices[:, 0]), axis=1)
        assert (area2 > 1e-10).all(), "degenerate triangles"
        assert abs(float(pos[:, 1].min())) < .002
        assert 1.73 < float(pos[:, 1].max()) < 1.87
        assert "TEXCOORD_0" in attrs
        image, = d["images"]
        view = d["bufferViews"][image["bufferView"]]
        image_size = struct.unpack_from(">II", self.buffer, view.get("byteOffset", 0)+16)
        assert image["mimeType"] == "image/png" and image_size == (512, 512)
        actual = {clip["name"]: clip for clip in d.get("animations", [])}
        expected = ({k: v for k, v in CLIPS.items() if k != "repair" or unit == "engineer"}
                    if lod == 0 else {})
        assert set(actual) == set(expected), actual.keys()
        clips = {}
        for name, (frames, loop, speed) in expected.items():
            clip = actual[name]
            assert clip["extras"] == {"fps": FPS, "loop": loop, "reference_speed_mps": speed}
            last_key_differs = False
            for channel in clip["channels"]:
                node = d["nodes"][channel["target"]["node"]]["name"]
                sampler = clip["samplers"][channel["sampler"]]
                times = self.data(sampler["input"]).ravel()
                assert np.allclose(times, np.arange(frames+1)/FPS, atol=2e-7), (name, times)
                output = self.data(sampler["output"])
                if node == "root":
                    assert np.allclose(output, output[0], atol=1e-6), name
                if not np.allclose(output[0], output[-1], atol=1e-5):
                    last_key_differs = True
            if loop:
                assert last_key_differs, name
            clips[name] = {"frames": frames if loop else frames+1, "keyframes": frames+1,
                           "seconds": frames/FPS, "loop": loop, "reference_speed_mps": speed}
        assert sum(c["frames"] for c in clips.values()) <= 1024
        return {"triangles": len(tris), "bones": len(BONES), "influences_max": int(n.max()),
                "min_xyz_m": pos.min(axis=0).tolist(), "max_xyz_m": pos.max(axis=0).tolist(),
                "clips": clips}


def fresh_import(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS
    bpy.ops.import_scene.gltf(filepath=str(path), bone_heuristic="BLENDER")
    mesh, = (o for o in bpy.context.scene.objects if o.type == "MESH" and o.data.materials)
    rig, = (o for o in bpy.context.scene.objects if o.type == "ARMATURE")
    return rig, mesh


def play(rig, action):
    for track in rig.animation_data.nla_tracks:
        track.mute = True
    rig.animation_data.action = action
    rig.animation_data.action_slot = action.slots[0]


def sample_actions(rig, unit):
    report = {}
    samples = [(k, v) for k, v in CLIPS.items() if k != "repair" or unit == "engineer"]
    for name, (frames, loop, speed) in samples:
        action = bpy.data.actions[name]
        assert tuple(action.frame_range) == (0.0, float(frames))
        play(rig, action)
        trajectory = []
        for frame in range(frames+1):
            bpy.context.scene.frame_set(frame)
            positions = np.array([tuple((rig.matrix_world @ b.head)) for b in rig.pose.bones])
            assert np.allclose(positions[0], 0, atol=1e-6)
            assert np.isfinite(positions).all()
            trajectory.append(positions)
        trajectory = np.array(trajectory)
        assert np.ptp(trajectory, axis=0).max() > .004
        # Record ankle velocity during planted frames (positive Blender Y).
        planted = []
        if speed:
            for side, shift in (("R", 0), ("L", .5)):
                i = list(BONES).index(f"foot.{side}")
                duty = (.29 if name == "move_fwd" else
                        .59 if name == "wounded_walk" and side == "R" else .52)
                phase = (np.arange(frames+1)/frames+shift) % 1.0
                mask = (phase[:-1] < duty) & (phase[1:] < duty) & (np.diff(phase) > 0)
                mask[-1] = False
                velocity = np.diff(trajectory[:, i, 1])[mask] * FPS
                assert np.allclose(velocity, speed, atol=.015), (name, side, velocity)
                planted.extend(velocity.tolist())
        report[name] = {
            "evaluated_samples": len(trajectory),
            "root_max_translation_m": float(np.abs(trajectory[:, 0]).max()),
            "joint_motion_max_m": float(np.ptp(trajectory, axis=0).max()),
            "planted_ankle_speed_mps": round(float(np.mean(planted)), 4) if planted else None,
        }
    return report


def captures(rig, mesh, unit, output, files):
    sys.path.insert(0, str(SKILLS / "blender-modeler/scripts"))
    import check_geometry
    import render_views
    play(rig, bpy.data.actions["fire_stand"])
    bpy.context.scene.frame_set(3)
    path = output / unit
    path.mkdir(parents=True, exist_ok=True)
    geometry = check_geometry.run(names=[mesh.name], spec={"ground": False},
                                  out_path=str(path / "fit.json"))
    assert not geometry["errors"], geometry["errors"]
    render_views.run(str(path), mode="shaded", res=340, samples=16,
                     names=[mesh.name], sheet_name=f"v3_{unit}_aim.png")
    res = 300
    shots = [("idle_stand", 22), ("move_fwd", 8), ("fire_stand", 3), ("fire_walk", 11),
             ("reload_stand", 20), ("reload_stand", 45), ("reload_stand", 76),
             ("wounded_walk", 17)]
    if unit == "engineer":
        shots += [("repair", 5), ("repair", 20), ("repair", 27)]
    tiles = []
    for name, frame in shots:
        play(rig, bpy.data.actions[name])
        bpy.context.scene.frame_set(frame)
        label = f"{name}_{frame:02}"
        az, el = (-80, 17) if name == "repair" and frame == 27 else (
            (-52, 25) if name == "reload_stand" else (36, 37))
        render_views.run(str(path), mode="shaded", res=res, samples=12, names=[mesh.name],
                         views=[(label, az, el, True)],
                         focus=((-0.78, -0.80, 0.0), (.78, .40, 1.80)))
        tiles.append(render_views._composite(str(path / f"shaded_{label}.png"), None, 0))
    render_views._write_sheet(tiles, res, str(path / f"v3_{unit}_motion.png"))

    play(rig, bpy.data.actions["fire_stand"])
    bpy.context.scene.frame_set(3)
    posed = {b.name: b.matrix_basis.copy() for b in rig.pose.bones}
    tiers = []
    for i in range(4):
        label = f"{unit}_lod{i}"
        if i > 0:
            previous = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=str((files / f"{label}.glb").resolve()),
                                     bone_heuristic="BLENDER")
            lower_rig, = (o for o in set(bpy.data.objects)-previous if o.type == "ARMATURE")
            for b in lower_rig.pose.bones:
                b.matrix_basis = posed[b.name]
            bpy.context.view_layer.update()
        # Equal framing makes lost volume or a shifted pivot visible.
        render_views.run(str(path), mode="shaded", res=res, samples=12, names=[label],
                         views=[(label, 34, 50, True)],
                         focus=((-0.61, -0.79, 0.0), (.61, .31, 1.79)))
        tiers.append(render_views._composite(str(path / f"shaded_{label}.png"), None, 0))
    render_views._write_sheet(tiers, res, str(path / f"v3_{unit}_lods.png"))
    return {"errors": geometry["errors"], "warnings": geometry["warnings"],
            "motion_sheet": [{"clip": k, "frame": f} for k, f in shots]}


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--glbs", type=Path, default=MODELS / "v2/units")
    args.add_argument("--out", type=Path, default=MODELS / "_work/v3/qa")
    args.add_argument("--unit", choices=("all", "infantry", "engineer"), default="all")
    args.add_argument("--render", action="store_true")
    a = args.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    a.out.mkdir(parents=True, exist_ok=True)
    checker = Path.home() / ".codex/skills/tactical-rts-assets/scripts/check_glb.py"
    hierarchy = GLB(MODELS / "v2/units/civilian_lod0.glb").hierarchy()
    assert hierarchy == GLB(MODELS / "v2/units/zombie_lod0.glb").hierarchy()
    for unit in ("infantry", "engineer") if a.unit == "all" else [a.unit]:
        report = {"unit": unit, "blender": bpy.app.version_string, "levels": []}
        for lod, budget in enumerate(LIMITS):
            path = (a.glbs / f"{unit}_lod{lod}.glb").resolve()
            glb = GLB(path)
            if lod == 0:
                binds = glb.data(glb.doc["skins"][0]["inverseBindMatrices"])
            record = glb.verify(lod, hierarchy, binds, unit)
            check = subprocess.run([sys.executable, str(checker), str(path),
                                    "--require-skin", "--self-contained", "--max-triangles", str(budget)],
                                   check=True, capture_output=True, text=True, encoding="utf-8")
            record["check_glb"] = json.loads(check.stdout)
            report["levels"].append(record)
        rig, mesh = fresh_import((a.glbs / f"{unit}_lod0.glb").resolve())
        report["reimport"] = sample_actions(rig, unit)
        if a.render:
            report["visual"] = captures(rig, mesh, unit, a.out.resolve(), a.glbs)
        (a.out / f"v3_{unit}_qa.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
        print(f"{unit}: structure and playback passed")


if __name__ == "__main__":
    main()
