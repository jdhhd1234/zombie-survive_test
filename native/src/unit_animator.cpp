#include "unit_animator.hpp"
#include "ai/tactics_data.hpp"

#include <algorithm>
#include <cmath>

// 이보다 느리면 서 있는 동작을 쓴다.
constexpr float MOVING_PACE = 0.3f;

void UnitAnimator::setClips(int kind, const godot::PackedFloat32Array& table)
{
    if (kind < 0 || kind >= UNIT_KIND_COUNT || table.size() != POSE_COUNT * CLIP_FIELDS)
    {
        return;
    }

    for (int pose = 0; pose < POSE_COUNT; ++pose)
    {
        UnitClip& clip = clips[kind][pose];
        clip.start = table[pose * CLIP_FIELDS];
        clip.count = table[pose * CLIP_FIELDS + 1];
        clip.refSpeed = table[pose * CLIP_FIELDS + 2];
        clip.loop = table[pose * CLIP_FIELDS + 3] > 0.5f;
    }
}

void UnitAnimator::advance(CrowdData& crowd, float delta)
{
    frames.resize(crowd.x.size());
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const int kind = crowd.kind[i];
        const std::uint8_t pose = choosePose(crowd, i);
        const UnitClip& clip = clips[kind][pose];
        if (clip.count <= 0.0f)
        {
            frames[i] = AnimFrame{};
            continue;
        }

        if (pose != crowd.animPose[i])
        {
            crowd.animPose[i] = pose;
            crowd.animPhase[i] = 0.0f;
            if (clip.loop)
            {
                crowd.animPhase[i] = startPhase(crowd, i) * clip.count;
            }
        }

        float rate = 1.0f;
        if (clip.refSpeed > 0.0f)
        {
            rate = crowd.pace[i] / clip.refSpeed;
        }
        float phase = crowd.animPhase[i] + delta * ANIM_FPS * rate;

        const float last = clip.count - 1.0f;
        float next = 0.0f;
        if (clip.loop)
        {
            phase = std::fmod(phase, clip.count);
            next = std::floor(phase) + 1.0f;
            if (next > last)
            {
                next = 0.0f;
            }
        }
        else
        {
            phase = std::min(phase, last);
            next = std::min(std::floor(phase) + 1.0f, last);
        }
        crowd.animPhase[i] = phase;

        const float current = std::floor(phase);
        frames[i] = AnimFrame{ clip.start + current, clip.start + next, phase - current };
    }
}

const std::vector<AnimFrame>& UnitAnimator::getFrames() const
{
    return frames;
}

std::uint8_t UnitAnimator::choosePose(const CrowdData& crowd, std::size_t index) const
{
    const int kind = crowd.kind[index];
    const bool moving = crowd.pace[index] > MOVING_PACE;

    std::uint8_t pose = POSE_IDLE;
    if (moving)
    {
        pose = POSE_MOVE;
    }
    if (kind == UNIT_KIND_ZOMBIE)
    {
        if (!moving && crowd.agent.aggro[index] != 0)
        {
            pose = POSE_ATTACK;
        }
    }
    else if (kind != UNIT_KIND_CIVILIAN)
    {
        pose = soldierPose(crowd, index, moving);
    }
    return resolve(kind, pose, moving);
}

std::uint8_t UnitAnimator::soldierPose(const CrowdData& crowd, std::size_t index, bool moving) const
{
    const AgentData& agent = crowd.agent;
    const std::uint8_t state = agent.state[index];

    if (state == SOLDIER_BROKEN || state == SOLDIER_RETREAT)
    {
        if (moving)
        {
            return POSE_MOVE;
        }
        return POSE_IDLE;
    }
    if (state == SOLDIER_WOUNDED)
    {
        if (moving)
        {
            return POSE_WOUNDED;
        }
        return POSE_IDLE;
    }
    if (state == SOLDIER_RELOAD)
    {
        if (moving)
        {
            return POSE_MOVE;
        }
        return POSE_RELOAD;
    }

    // 기억한 좀비가 하나라도 있으면 사격 자세를 취한다.
    bool engaged = false;
    const std::size_t first = index * MEMORY_SLOTS;
    for (std::size_t slot = first; slot < first + MEMORY_SLOTS; ++slot)
    {
        if (agent.memUid[slot] != NO_UID)
        {
            engaged = true;
        }
    }

    if (engaged && moving)
    {
        return POSE_FIRE_MOVE;
    }
    if (engaged)
    {
        return POSE_FIRE;
    }
    if (moving)
    {
        return POSE_MOVE;
    }
    return POSE_IDLE;
}

std::uint8_t UnitAnimator::resolve(int kind, std::uint8_t pose, bool moving) const
{
    // 클립이 없는 동작은 이동 중이면 이동, 아니면 대기로 대신한다.
    if (hasClip(kind, pose))
    {
        return pose;
    }
    if (moving && hasClip(kind, POSE_MOVE))
    {
        return POSE_MOVE;
    }
    return POSE_IDLE;
}

bool UnitAnimator::hasClip(int kind, std::uint8_t pose) const
{
    return clips[kind][pose].count > 0.0f;
}

float UnitAnimator::startPhase(const CrowdData& crowd, std::size_t index) const
{
    // 같은 동작을 하는 유닛들이 발을 맞추지 않도록 uid로 시작 위치를 흩뜨린다.
    std::uint32_t h = crowd.agent.uid[index] * 2654435761u;
    h ^= h >> 16;
    return static_cast<float>(h & 0xFFFFu) / 65536.0f;
}
