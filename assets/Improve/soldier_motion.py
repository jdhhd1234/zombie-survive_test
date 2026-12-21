"""Original in-place unit poses evaluated in Blender coordinates (front -Y)."""

from math import cos, pi, sin, sqrt

import bpy

from mathutils import Matrix, Quaternion, Vector


FPS = 30
# (game samples, loop, reference speed in m/s)
CLIPS = {
    "idle_stand": (60, True, 0.0),
    "move_fwd": (19, True, 6.0),
    "fire_stand": (15, True, 0.0),
    "fire_walk": (24, True, 2.5),
    "reload_stand": (90, False, 0.0),
    "wounded_walk": (32, True, 2.0),
    "repair": (60, True, 0.0),
}


def rotation(axis, angle):
    return Quaternion(Vector(axis), angle)


def transform(position, quaternion):
    result = quaternion.to_matrix().to_4x4()
    result.translation = position
    return result


def ease(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3.0 - 2.0 * x)


def envelope(t, start, peak, stop):
    return ease((t-start)/(peak-start)) * (1.0-ease((t-peak)/(stop-peak)))


class Pose:
    def __init__(self, rig):
        self.bones = rig.data.bones
        self.world = {}

    def get(self, name):
        if name in self.world:
            return self.world[name]
        bone = self.bones[name]
        if not bone.parent:
            return bone.matrix_local.copy()
        return (self.get(bone.parent.name) @ bone.parent.matrix_local.inverted()
                @ bone.matrix_local)

    def turn(self, name, axis, angle):
        current = self.get(name)
        self.world[name] = transform(
            current.translation, rotation(axis, angle) @ current.to_quaternion())

    def point(self, name, current, start, end):
        axis = current.to_3x3() @ Vector((0, 1, 0))
        swing = axis.rotation_difference(end-start)
        self.world[name] = transform(start, swing @ current.to_quaternion())

    def chain(self, upper, lower, tip, goal, pole, tip_rotation):
        a, b, c = self.get(upper), self.get(lower), self.get(tip)
        start = a.translation
        l1 = (b.translation-start).length
        l2 = (c.translation-b.translation).length
        direction = (goal-start).normalized()
        reach = min(l1+l2-.001, max(abs(l1-l2)+.001, (goal-start).length))
        along = (reach*reach + l1*l1 - l2*l2)/(2*reach)
        bend = (pole - direction * pole.dot(direction)).normalized()
        joint = start + direction*along + bend*sqrt(max(0, l1*l1-along*along))
        end = start + direction*reach
        self.point(upper, a, start, joint)
        self.point(lower, b, joint, end)
        self.world[tip] = transform(end, tip_rotation)

    def apply(self, rig):
        for bone in rig.pose.bones:
            data = bone.bone
            parent_args = {}
            if data.parent:
                parent_args = {
                    "parent_matrix": self.get(data.parent.name),
                    "parent_matrix_local": data.parent.matrix_local,
                }
            bone.matrix_basis = data.convert_local_to_pose(
                self.get(bone.name), data.matrix_local, invert=True, **parent_args)


class Motion:
    # Grip sockets are authored in the supplied prop's Blender coordinates.
    def __init__(self, rig, mag_socket):
        self.rig = rig
        self.mag = Vector(mag_socket)
        self.grip = {
            "R": Vector((-.013, .022, .016)),
            "L": self.mag + Vector((.028, .060, -.047)),
        }
        self.hand_delta = {
            "R": rotation((0, 1, 0), -.39),
            "L": rotation((1, 0, 0), -1.01) @ rotation((0, 1, 0), .44),
        }

    def bind_equipment(self, side):
        return Matrix.Translation(self.rig.data.bones[f"hand.{side}"].head_local) @ (
            self.hand_delta[side].inverted().to_matrix().to_4x4()
            @ Matrix.Translation(-self.grip[side]))

    def gait(self, pose, name, phase):
        running = name == "move_fwd"
        hurt = name == "wounded_walk"
        n, _, speed = CLIPS[name]
        targets = []
        correction = 0.0
        for side, sign, shift in (("R", -1, 0), ("L", 1, .5)):
            p = (phase+shift) % 1.0
            duty = .29 if running else (.59 if hurt and sign < 0 else .52)
            sweep = duty*speed*n/FPS
            height = .304 if running else (.095 if hurt and sign > 0 else .16)
            if p < duty:
                fore = (p/duty-.5)*sweep
                lift = 0.0
                pitch = 0.0
            else:
                u = (p-duty)/(1-duty)
                fore = (.5-ease(u))*sweep
                lift = height*sin(pi*u)**1.45
                pitch = (-.64 if running else -.29)*sin(2*pi*u)
            foot = self.rig.data.bones[f"foot.{side}"]
            goal = Vector((sign*(.115 if running else .121), fore, .109+lift))
            targets.append((side, sign, foot, goal, pitch))
            if p < duty:
                hip = pose.get(f"thigh.{side}").translation
                knee = pose.get(f"shin.{side}").translation
                ankle = pose.get(foot.name).translation
                reach = (knee-hip).length + (ankle-knee).length - .012
                horizontal = (goal.xy-hip.xy).length
                standing = sqrt(max(.03, reach*reach-horizontal*horizontal))
                correction = max(correction, hip.z-goal.z-standing)
        if correction:
            pose.world["pelvis"].translation.z -= correction
        for side, sign, foot, goal, pitch in targets:
            pose.chain(f"thigh.{side}", f"shin.{side}", foot.name, goal,
                       Vector((sign*.09, -1, 0)),
                       rotation((1, 0, 0), pitch) @ foot.matrix_local.to_quaternion())

    def feet(self, pose, kneeling, braced):
        for side, sign in (("R", -1), ("L", 1)):
            foot = self.rig.data.bones[f"foot.{side}"]
            goal = Vector((sign*.135, -.018+sign*.09 if braced else 0, .109))
            pitch = 0.0
            if kneeling:
                goal = Vector((sign*.15, .43 if sign < 0 else -.385,
                               .104 if sign < 0 else .109))
                pitch = 1.06 if sign < 0 else 0.0
            pose.chain(f"thigh.{side}", f"shin.{side}", foot.name, goal,
                       Vector((sign*.13, -1, 0)),
                       rotation((1, 0, 0), pitch) @ foot.matrix_local.to_quaternion())

    def evaluate(self, name, phase):
        a = phase*2*pi
        moving = name in ("move_fwd", "fire_walk", "wounded_walk")
        running = name == "move_fwd"
        firing = name.startswith("fire")
        loading = name == "reload_stand"
        kneeling = name == "repair"
        hurt = name == "wounded_walk"
        breath = sin(a)*.006
        hunch = .14 if running else (.16 if hurt else .05)
        hip_drop = (.15 if running else .139) if moving else .045
        rock = sin(a) * (.025 if moving else .008)
        if kneeling:
            hip_drop, hunch = .423, .22
        pose = Pose(self.rig)
        hip = pose.get("pelvis")
        hip.translation += Vector((rock, -.028 if running else (.075 if kneeling else .014),
                                   -hip_drop + breath + (.037*cos(2*a) if running else
                                                        .014*cos(2*a) if moving else 0)))
        pose.world["pelvis"] = hip
        pose.turn("pelvis", (0, 0, 1), .10*sin(a) if moving else 0.0)
        if moving:
            self.gait(pose, name, phase)
        else:
            self.feet(pose, kneeling, firing or loading)
        pose.turn("spine", (1, 0, 0), hunch)
        pose.turn("chest", (0, 0, 1), (-.075*sin(a) if moving else .028*sin(a)))
        pose.turn("neck", (1, 0, 0), -.12 if running else -.055)
        pose.turn("head", (1, 0, 0), .35 if kneeling else .06 if loading else 0.0)

        chest = pose.get("chest")
        butt = Vector((-.168, -.110, chest.translation.z+.203))
        yaw, pitch = .36, .47
        recoil = 0.0
        if firing:
            shot_phase = phase if name == "fire_stand" else (2*phase) % 1.0
            recoil = envelope(shot_phase, .044, .168, .67)
            yaw, pitch = .13 + .018*sin(a), .055 - .13*recoil
            butt += Vector((-.006, .023*recoil, .078))
        if running:
            yaw += .095*sin(a)
            pitch += .09*cos(a)
        if loading:
            lower = envelope(phase, .04, .40, .97)
            yaw, pitch = .14+.57*lower, .06+.25*lower
            butt += Vector((.025*lower, -.049*lower, .078-.13*lower))
        if kneeling:
            yaw, pitch = .73 + .070*sin(2*a), .88 + .10*cos(2*a)
            butt = Vector((-.24, -.25 + .04*sin(2*a), .99 + breath))
        weapon_rotation = rotation((0, 0, 1), yaw) @ rotation((1, 0, 0), pitch)
        origin = butt - weapon_rotation @ Vector((0, .285, .138))
        for side, sign in (("R", -1), ("L", 1)):
            wrist = self.grip[side].copy()
            twist = Quaternion()
            if side == "L" and loading:
                pull = envelope(phase, .18, .48, .88)
                handoff = envelope(phase, .34, .55, .75)
                wrist += Vector((.05*handoff, .14*handoff, -.27*pull))
                twist = rotation((0, 1, 0), -.48*handoff)
            hand = self.rig.data.bones[f"hand.{side}"]
            goal = origin + weapon_rotation @ wrist
            hand_rotation = (weapon_rotation @ twist @ self.hand_delta[side]
                             @ hand.matrix_local.to_quaternion())
            pose.chain(f"upper_arm.{side}", f"forearm.{side}", hand.name, goal,
                       Vector((sign*.95, .32, -.75)), hand_rotation)
        return pose

    def actions(self, repair):
        rig = self.rig
        rig.animation_data_create()
        for name, (n, loop, speed) in CLIPS.items():
            if name == "repair" and not repair:
                continue
            action = bpy.data.actions.new(name)
            action.use_fake_user = True
            action["loop"] = loop
            action["fps"] = FPS
            action["reference_speed_mps"] = speed
            rig.animation_data.action = action
            slot = action.slots.new(id_type="OBJECT", name=rig.name)
            rig.animation_data.action_slot = slot
            previous_rotations = {}
            for i in range(n+1):
                # Keep the exact clip duration. End the interpolation a fraction
                # before the wrap, with no duplicate start key.
                phase = (n-.24)/n if loop and i == n else i/n
                self.evaluate(name, phase).apply(rig)
                for bone in rig.pose.bones:
                    q = bone.rotation_quaternion.copy()
                    if bone.name in previous_rotations:
                        q.make_compatible(previous_rotations[bone.name])
                    bone.rotation_quaternion = q
                    previous_rotations[bone.name] = q
                    bone.keyframe_insert(data_path="rotation_quaternion", frame=i)
                    if bone.name in ("root", "pelvis"):
                        bone.keyframe_insert(data_path="location", frame=i)
            for curve in action.layers[0].strips[0].channelbag(slot).fcurves:
                for key in curve.keyframe_points:
                    key.interpolation = "LINEAR"
            rig.animation_data.action = None
            track = rig.animation_data.nla_tracks.new()
            track.name = name
            strip = track.strips.new(name, 0, action)
            strip.action_slot = slot
            track.mute = True
        for bone in rig.pose.bones:
            bone.matrix_basis = Matrix.Identity(4)


