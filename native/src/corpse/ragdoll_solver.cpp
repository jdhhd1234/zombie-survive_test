#include "ragdoll_solver.hpp"

#include <algorithm>
#include <cmath>

void RagdollSolver::begin(const DollRig& rig, const CorpseSlot& corpse, Ragdoll& doll) const
{
    const int frames = static_cast<int>(rig.poses.size()) / DOLL_POINTS;
    const int frame = std::clamp(corpse.frame - rig.firstFrame, 0, frames - 1);
    for (int p = 0; p < DOLL_POINTS; ++p)
    {
        const std::size_t i = static_cast<std::size_t>(p);
        doll.points[i] = corpse.place.xform(rig.poses[static_cast<std::size_t>(frame * DOLL_POINTS + p)]);
        doll.points[i].y = std::max(static_cast<float>(doll.points[i].y), DOLL_RADIUS);
        doll.before[i] = doll.points[i];
    }
    doll.awake = true;
    doll.idle = 0.0f;
    doll.age = 0.0f;
}

void RagdollSolver::step(
    const DollRig& rig, std::vector<Ragdoll>& dolls, const std::vector<Pusher>& pushers) const
{
    for (Ragdoll& doll : dolls)
    {
        if (doll.slot >= 0 && doll.awake)
        {
            integrate(doll);
        }
    }
    for (int pass = 0; pass < DOLL_ITERATIONS; ++pass)
    {
        for (std::size_t i = 0; i < dolls.size(); ++i)
        {
            if (dolls[i].slot < 0 || !dolls[i].awake)
            {
                continue;
            }
            hold(rig, dolls[i]);
            for (const Pusher& pusher : pushers)
            {
                pushOut(dolls[i], pusher);
            }
            for (std::size_t j = 0; j < dolls.size() && pass == 0; ++j)
            {
                // 둘 다 깨어 있으면 한 번만 민다.
                if (dolls[j].slot >= 0 && j != i && (j > i || !dolls[j].awake))
                {
                    separate(dolls[i], dolls[j]);
                }
            }
        }
    }
    for (Ragdoll& doll : dolls)
    {
        if (doll.slot >= 0 && doll.awake)
        {
            settle(doll);
        }
    }
}

bool RagdollSolver::touches(const Pusher& pusher, const godot::Vector3& point) const
{
    const float dx = static_cast<float>(point.x) - pusher.x;
    const float dz = static_cast<float>(point.z) - pusher.z;
    const float ahead = dx * pusher.sinA + dz * pusher.cosA;
    const float aside = dx * pusher.cosA - dz * pusher.sinA;
    return point.y < PUSH_HEIGHT && std::abs(ahead) < pusher.halfLength + PUSH_REACH
        && std::abs(aside) < pusher.halfWidth + PUSH_REACH;
}

void RagdollSolver::integrate(Ragdoll& doll) const
{
    for (std::size_t p = 0; p < DOLL_POINTS; ++p)
    {
        godot::Vector3 move = (doll.points[p] - doll.before[p]) * DOLL_DAMPING;
        if (doll.points[p].y <= DOLL_RADIUS + 0.01f)
        {
            move.x *= DOLL_FRICTION;
            move.z *= DOLL_FRICTION;
        }
        move = move.limit_length(DOLL_MAX_SPEED * DOLL_STEP);
        move.y -= DOLL_GRAVITY * DOLL_STEP * DOLL_STEP;
        doll.before[p] = doll.points[p];
        doll.points[p] += move;
    }
}

void RagdollSolver::hold(const DollRig& rig, Ragdoll& doll) const
{
    constexpr std::array<std::array<int, 2>, 10> sticks = { { { DOLL_PELVIS, DOLL_SHOULDER_L },
        { DOLL_PELVIS, DOLL_SHOULDER_R }, { DOLL_SHOULDER_L, DOLL_SHOULDER_R }, { DOLL_HEAD, DOLL_SHOULDER_L },
        { DOLL_HEAD, DOLL_SHOULDER_R }, { DOLL_HEAD, DOLL_PELVIS }, { DOLL_HAND_L, DOLL_SHOULDER_L },
        { DOLL_HAND_R, DOLL_SHOULDER_R }, { DOLL_FOOT_L, DOLL_PELVIS }, { DOLL_FOOT_R, DOLL_PELVIS } } };
    for (const std::array<int, 2>& stick : sticks)
    {
        const godot::Vector3& a = rig.rest[static_cast<std::size_t>(stick[0])];
        const godot::Vector3& b = rig.rest[static_cast<std::size_t>(stick[1])];
        pull(doll, stick[0], stick[1], static_cast<float>(a.distance_to(b)));
    }
    for (godot::Vector3& point : doll.points)
    {
        point.y = std::max(static_cast<float>(point.y), DOLL_RADIUS);
    }
}

void RagdollSolver::pull(Ragdoll& doll, int a, int b, float length) const
{
    godot::Vector3& from = doll.points[static_cast<std::size_t>(a)];
    godot::Vector3& to = doll.points[static_cast<std::size_t>(b)];
    const godot::Vector3 gap = to - from;
    const float distance = static_cast<float>(gap.length());
    if (distance < 0.0001f)
    {
        return;
    }
    const godot::Vector3 shift = gap * (0.5f * (distance - length) / distance);
    from += shift;
    to -= shift;
}

void RagdollSolver::pushOut(Ragdoll& doll, const Pusher& pusher) const
{
    // shortcut: 시체는 건물에 막히지 않는다. 벽을 뚫는 것이 눈에 띄면 NavWorld로 밀어낸다.
    for (godot::Vector3& point : doll.points)
    {
        if (!touches(pusher, point))
        {
            continue;
        }
        const float dx = static_cast<float>(point.x) - pusher.x;
        const float dz = static_cast<float>(point.z) - pusher.z;
        const float ahead = dx * pusher.sinA + dz * pusher.cosA;
        const float aside = dx * pusher.cosA - dz * pusher.sinA;
        const float outAhead = pusher.halfLength + PUSH_REACH - std::abs(ahead);
        const float outAside = pusher.halfWidth + PUSH_REACH - std::abs(aside);
        // 가장 가까운 면으로 내보낸다. 앞면에 닿은 시체는 차를 따라 밀려간다.
        if (outAhead < outAside)
        {
            const float push = std::copysign(outAhead, ahead);
            point.x += push * pusher.sinA;
            point.z += push * pusher.cosA;
        }
        else
        {
            const float push = std::copysign(outAside, aside);
            point.x += push * pusher.cosA;
            point.z -= push * pusher.sinA;
        }
    }
}

void RagdollSolver::separate(Ragdoll& a, Ragdoll& b) const
{
    const godot::Vector3 gap = b.points[DOLL_PELVIS] - a.points[DOLL_PELVIS];
    const float distance = static_cast<float>(gap.length());
    if (distance >= DOLL_ROOM || distance < 0.0001f)
    {
        return;
    }
    // 겹친 몸은 옆보다 위로 밀려 더미가 된다. 잠든 몸은 움직이지 않는다.
    godot::Vector3 push = gap / distance * (DOLL_ROOM - distance) * 0.3f;
    const float lift = std::abs(static_cast<float>(push.length())) * 0.6f;
    if (gap.y >= 0.0f)
    {
        push.y += lift;
    }
    else
    {
        push.y -= lift;
    }
    for (godot::Vector3& point : a.points)
    {
        point -= push;
    }
    if (b.awake)
    {
        for (godot::Vector3& point : b.points)
        {
            point += push;
        }
    }
}

void RagdollSolver::settle(Ragdoll& doll) const
{
    doll.age += DOLL_STEP;
    float fastest = 0.0f;
    for (std::size_t p = 0; p < DOLL_POINTS; ++p)
    {
        doll.points[p].y = std::max(static_cast<float>(doll.points[p].y), DOLL_RADIUS);
        fastest = std::max(fastest, static_cast<float>(doll.points[p].distance_to(doll.before[p])) / DOLL_STEP);
    }
    if (fastest > DOLL_REST_SPEED)
    {
        doll.idle = 0.0f;
        return;
    }
    doll.idle += DOLL_STEP;
    doll.awake = doll.idle < DOLL_REST_TIME;
}

std::array<godot::Transform3D, PART_COUNT> RagdollSolver::pose(const DollRig& rig, const Ragdoll& doll) const
{
    const std::array<godot::Vector3, DOLL_JOINTS>& rest = rig.rest;
    const godot::Basis now
        = torsoBasis(doll.points[DOLL_PELVIS], doll.points[DOLL_SHOULDER_L], doll.points[DOLL_SHOULDER_R]);
    const godot::Basis before = torsoBasis(rest[DOLL_PELVIS], rest[DOLL_SHOULDER_L], rest[DOLL_SHOULDER_R]);
    const godot::Basis turn = now * before.transposed();
    const godot::Transform3D torso(turn, doll.points[DOLL_PELVIS] - turn.xform(rest[DOLL_PELVIS]));
    const godot::Vector3 neck = (rest[DOLL_SHOULDER_L] + rest[DOLL_SHOULDER_R]) * 0.5f;

    std::array<godot::Transform3D, PART_COUNT> parts;
    parts[PART_TORSO] = torso;
    parts[PART_HEAD] = limb(torso, neck, rest[DOLL_HEAD], doll.points[DOLL_HEAD]);
    parts[PART_ARM_L] = limb(torso, rest[DOLL_SHOULDER_L], rest[DOLL_HAND_L], doll.points[DOLL_HAND_L]);
    parts[PART_ARM_R] = limb(torso, rest[DOLL_SHOULDER_R], rest[DOLL_HAND_R], doll.points[DOLL_HAND_R]);
    parts[PART_LEG_L] = limb(torso, rest[DOLL_HIP_L], rest[DOLL_FOOT_L], doll.points[DOLL_FOOT_L]);
    parts[PART_LEG_R] = limb(torso, rest[DOLL_HIP_R], rest[DOLL_FOOT_R], doll.points[DOLL_FOOT_R]);
    return parts;
}

godot::Basis RagdollSolver::torsoBasis(
    const godot::Vector3& pelvis, const godot::Vector3& left, const godot::Vector3& right) const
{
    const godot::Vector3 up = ((left + right) * 0.5f - pelvis).normalized();
    godot::Vector3 side = left - right;
    side = (side - up * up.dot(side)).normalized();
    if (side.length_squared() < 0.5f)
    {
        side = godot::Vector3(1.0f, 0.0f, 0.0f);
    }
    return godot::Basis(side, up, side.cross(up));
}

godot::Transform3D RagdollSolver::limb(const godot::Transform3D& torso, const godot::Vector3& restRoot,
    const godot::Vector3& restTip, const godot::Vector3& tip) const
{
    const godot::Vector3 root = torso.xform(restRoot);
    const godot::Vector3 from = torso.basis.xform(restTip - restRoot).normalized();
    const godot::Vector3 to = (tip - root).normalized();
    godot::Vector3 axis = from.cross(to);
    const float sine = static_cast<float>(axis.length());
    godot::Basis turn = torso.basis;
    if (sine > 0.0001f)
    {
        const float angle = std::atan2(sine, static_cast<float>(from.dot(to)));
        turn = godot::Basis(axis / sine, angle) * torso.basis;
    }
    return godot::Transform3D(turn, root - turn.xform(restRoot));
}
