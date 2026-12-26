#include "corpse_system.hpp"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/error_macros.hpp>

#include <algorithm>
#include <cmath>
#include <cstring>

constexpr int MAX_STEPS = 8; // 한 번에 따라잡는 단계 수. 넘는 시간은 버린다

void CorpseSystem::setup(int capacity, int ragdolls)
{
    ERR_FAIL_COND(capacity <= 0 || ragdolls <= 0);
    slots.assign(static_cast<std::size_t>(capacity), CorpseSlot());
    dolls.assign(static_cast<std::size_t>(ragdolls), Ragdoll());
}

void CorpseSystem::setRig(const godot::PackedInt32Array& parts, const godot::PackedVector3Array& rest)
{
    ERR_FAIL_COND(rest.size() != DOLL_JOINTS);
    rig.parts.clear();
    for (std::int64_t bone = 0; bone < parts.size(); ++bone)
    {
        rig.parts.push_back(std::clamp(static_cast<int>(parts[bone]), 0, PART_COUNT - 1));
    }
    for (std::int64_t joint = 0; joint < DOLL_JOINTS; ++joint)
    {
        rig.rest[static_cast<std::size_t>(joint)] = rest[joint];
    }
}

void CorpseSystem::setPoses(const godot::PackedVector3Array& points, int firstFrame)
{
    ERR_FAIL_COND(points.is_empty() || points.size() % DOLL_POINTS != 0);
    rig.poses.clear();
    for (std::int64_t i = 0; i < points.size(); ++i)
    {
        rig.poses.push_back(points[i]);
    }
    rig.firstFrame = firstFrame;
}

void CorpseSystem::place(int slot, const godot::Transform3D& transform, int frame, bool flat)
{
    ERR_FAIL_INDEX(slot, static_cast<int>(slots.size()));
    CorpseSlot& corpse = slots[static_cast<std::size_t>(slot)];
    if (corpse.row >= 0)
    {
        dolls[static_cast<std::size_t>(corpse.row)] = Ragdoll();
        moved = true;
    }
    corpse.used = true;
    corpse.flat = flat;
    corpse.row = -1;
    corpse.frame = frame;
    corpse.place = transform;
    corpse.middle = transform.xform(rig.rest[DOLL_PELVIS]);
}

void CorpseSystem::step(float delta, const godot::PackedFloat32Array& values)
{
    std::vector<Pusher> pushers;
    for (std::int64_t i = 0; i + PUSHER_FIELDS <= values.size(); i += PUSHER_FIELDS)
    {
        Pusher pusher;
        pusher.x = values[i];
        pusher.z = values[i + 1];
        pusher.sinA = std::sin(values[i + 2]);
        pusher.cosA = std::cos(values[i + 2]);
        pusher.halfWidth = values[i + 3] * 0.5f;
        pusher.halfLength = values[i + 4] * 0.5f;
        pusher.speed = values[i + 5];
        pusher.heavy = values[i + 3] > HEAVY_WIDTH;
        pushers.push_back(pusher);
    }
    if (!rig.poses.empty())
    {
        for (const Pusher& pusher : pushers)
        {
            if (std::abs(pusher.speed) > PUSH_SPEED)
            {
                contact(pusher);
            }
        }
    }

    pending = std::min(pending + delta, DOLL_STEP * MAX_STEPS);
    const bool active = getAwakeCount() > 0;
    while (pending >= DOLL_STEP)
    {
        pending -= DOLL_STEP;
        if (active)
        {
            solver.step(rig, dolls, pushers);
        }
    }
    moved = moved || active;
    for (const Ragdoll& doll : dolls)
    {
        if (doll.slot >= 0)
        {
            slots[static_cast<std::size_t>(doll.slot)].middle = doll.points[DOLL_PELVIS];
        }
    }
    countLoads(pushers);
}

void CorpseSystem::contact(const Pusher& pusher)
{
    // shortcut: 유닛마다 모든 시체를 훑는다. 시체를 수천 구로 늘리면 격자로 나눈다.
    for (std::size_t i = 0; i < slots.size(); ++i)
    {
        CorpseSlot& corpse = slots[i];
        const float dx = static_cast<float>(corpse.middle.x) - pusher.x;
        const float dz = static_cast<float>(corpse.middle.z) - pusher.z;
        const float near = pusher.halfLength + pusher.halfWidth + 1.5f;
        if (!corpse.used || corpse.flat || dx * dx + dz * dz > near * near)
        {
            continue;
        }
        if (corpse.row >= 0)
        {
            Ragdoll& doll = dolls[static_cast<std::size_t>(corpse.row)];
            for (const godot::Vector3& point : doll.points)
            {
                if (!doll.awake && solver.touches(pusher, point))
                {
                    doll.awake = true;
                    doll.idle = 0.0f;
                }
            }
            continue;
        }
        if (!solver.touches(pusher, corpse.middle))
        {
            continue;
        }
        int row = -1;
        if (!pusher.heavy || !slips(static_cast<int>(i)))
        {
            row = findRow();
        }
        if (row < 0)
        {
            // 밑으로 깔렸거나 래그돌 자리가 없다. 병사가 밟은 시체는 그대로 둔다.
            if (pusher.heavy)
            {
                corpse.flat = true;
                flattened.push_back(static_cast<int>(i));
            }
            continue;
        }
        Ragdoll& doll = dolls[static_cast<std::size_t>(row)];
        solver.begin(rig, corpse, doll);
        doll.slot = static_cast<int>(i);
        corpse.row = row;
        awakened.push_back(static_cast<int>(i));
        moved = true;
    }
}

int CorpseSystem::findRow()
{
    int oldest = -1;
    for (std::size_t row = 0; row < dolls.size(); ++row)
    {
        if (dolls[row].slot < 0)
        {
            return static_cast<int>(row);
        }
        if (!dolls[row].awake && (oldest < 0 || dolls[row].age > dolls[static_cast<std::size_t>(oldest)].age))
        {
            oldest = static_cast<int>(row);
        }
    }
    if (oldest >= 0)
    {
        freeRow(static_cast<std::size_t>(oldest));
    }
    return oldest;
}

void CorpseSystem::freeRow(std::size_t row)
{
    const Ragdoll& doll = dolls[row];
    const godot::Vector3 spine
        = (doll.points[DOLL_SHOULDER_L] + doll.points[DOLL_SHOULDER_R]) * 0.5f - doll.points[DOLL_PELVIS];
    const godot::Vector3& middle = doll.points[DOLL_PELVIS];
    returned.insert(returned.end(), { static_cast<float>(doll.slot), static_cast<float>(middle.x),
                                        static_cast<float>(middle.z),
                                        std::atan2(static_cast<float>(spine.x), static_cast<float>(spine.z)) });
    slots[static_cast<std::size_t>(doll.slot)].row = -1;
    dolls[row] = Ragdoll();
}

bool CorpseSystem::slips(int slot)
{
    luck = luck * 1664525u + 1013904223u + static_cast<std::uint32_t>(slot);
    return static_cast<float>(luck >> 16) / 65536.0f < SLIP_CHANCE;
}

void CorpseSystem::countLoads(const std::vector<Pusher>& pushers)
{
    loads.assign(pushers.size() * 2, 0);
    for (std::size_t p = 0; p < pushers.size(); ++p)
    {
        const Pusher& pusher = pushers[p];
        if (!pusher.heavy)
        {
            continue;
        }
        for (const CorpseSlot& corpse : slots)
        {
            if (!corpse.used || corpse.flat)
            {
                continue;
            }
            const float dx = static_cast<float>(corpse.middle.x) - pusher.x;
            const float dz = static_cast<float>(corpse.middle.z) - pusher.z;
            const float ahead = dx * pusher.sinA + dz * pusher.cosA;
            const float aside = dx * pusher.cosA - dz * pusher.sinA;
            const float gap = std::abs(ahead) - pusher.halfLength;
            if (std::abs(aside) > pusher.halfWidth + LOAD_SIDE || gap < -PUSH_REACH || gap > LOAD_DEPTH)
            {
                continue;
            }
            std::size_t side = 0;
            if (ahead < 0.0f)
            {
                side = 1;
            }
            ++loads[p * 2 + side];
        }
    }
}

godot::PackedInt32Array CorpseSystem::getLoads() const
{
    godot::PackedInt32Array result;
    for (const int load : loads)
    {
        result.push_back(load);
    }
    return result;
}

int CorpseSystem::getAwakeCount() const
{
    int count = 0;
    for (const Ragdoll& doll : dolls)
    {
        if (doll.slot >= 0 && doll.awake)
        {
            ++count;
        }
    }
    return count;
}

godot::Vector3 CorpseSystem::getPosition(int slot) const
{
    ERR_FAIL_INDEX_V(slot, static_cast<int>(slots.size()), godot::Vector3());
    return slots[static_cast<std::size_t>(slot)].middle;
}

godot::PackedInt32Array CorpseSystem::takeAwakened()
{
    godot::PackedInt32Array result;
    for (const int slot : awakened)
    {
        result.push_back(slot);
    }
    awakened.clear();
    return result;
}

godot::PackedFloat32Array CorpseSystem::takeReturned()
{
    godot::PackedFloat32Array result;
    for (const float value : returned)
    {
        result.push_back(value);
    }
    returned.clear();
    return result;
}

godot::PackedInt32Array CorpseSystem::takeFlattened()
{
    godot::PackedInt32Array result;
    for (const int slot : flattened)
    {
        result.push_back(slot);
    }
    flattened.clear();
    return result;
}

bool CorpseSystem::takeMoved()
{
    const bool result = moved;
    moved = false;
    return result;
}

godot::PackedByteArray CorpseSystem::getBones() const
{
    const std::size_t bones = rig.parts.size();
    std::vector<float> values(dolls.size() * bones * 12, 0.0f);
    for (std::size_t row = 0; row < dolls.size(); ++row)
    {
        if (dolls[row].slot < 0)
        {
            continue;
        }
        const std::array<godot::Transform3D, PART_COUNT> parts = solver.pose(rig, dolls[row]);
        for (std::size_t bone = 0; bone < bones; ++bone)
        {
            const godot::Transform3D& place = parts[static_cast<std::size_t>(rig.parts[bone])];
            float* out = &values[(row * bones + bone) * 12];
            for (int line = 0; line < 3; ++line)
            {
                out[line * 4] = place.basis.rows[line].x;
                out[line * 4 + 1] = place.basis.rows[line].y;
                out[line * 4 + 2] = place.basis.rows[line].z;
                out[line * 4 + 3] = place.origin[line];
            }
        }
    }
    godot::PackedByteArray bytes;
    bytes.resize(static_cast<std::int64_t>(values.size() * sizeof(float)));
    std::memcpy(bytes.ptrw(), values.data(), values.size() * sizeof(float));
    return bytes;
}

void CorpseSystem::_bind_methods()
{
    using godot::ClassDB;
    using godot::D_METHOD;

    ClassDB::bind_method(D_METHOD("setup", "capacity", "ragdolls"), &CorpseSystem::setup);
    ClassDB::bind_method(D_METHOD("set_rig", "parts", "rest"), &CorpseSystem::setRig);
    ClassDB::bind_method(D_METHOD("set_poses", "points", "first_frame"), &CorpseSystem::setPoses);
    ClassDB::bind_method(D_METHOD("place", "slot", "transform", "frame", "flat"), &CorpseSystem::place);
    ClassDB::bind_method(D_METHOD("step", "delta", "pushers"), &CorpseSystem::step);
    ClassDB::bind_method(D_METHOD("get_loads"), &CorpseSystem::getLoads);
    ClassDB::bind_method(D_METHOD("get_awake_count"), &CorpseSystem::getAwakeCount);
    ClassDB::bind_method(D_METHOD("get_position", "slot"), &CorpseSystem::getPosition);
    ClassDB::bind_method(D_METHOD("take_awakened"), &CorpseSystem::takeAwakened);
    ClassDB::bind_method(D_METHOD("take_returned"), &CorpseSystem::takeReturned);
    ClassDB::bind_method(D_METHOD("take_flattened"), &CorpseSystem::takeFlattened);
    ClassDB::bind_method(D_METHOD("take_moved"), &CorpseSystem::takeMoved);
    ClassDB::bind_method(D_METHOD("get_bones"), &CorpseSystem::getBones);

    BIND_CONSTANT(PUSHER_FIELDS);
    BIND_CONSTANT(DOLL_POINTS);
    BIND_CONSTANT(PART_TORSO);
    BIND_CONSTANT(PART_HEAD);
    BIND_CONSTANT(PART_ARM_L);
    BIND_CONSTANT(PART_ARM_R);
    BIND_CONSTANT(PART_LEG_L);
    BIND_CONSTANT(PART_LEG_R);
}
