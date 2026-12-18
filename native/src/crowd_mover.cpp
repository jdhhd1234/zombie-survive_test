#include "crowd_mover.hpp"

#include <algorithm>
#include <cmath>
#include <utility>

// 한 이동 단계에 새로 만드는 경로 수. 나머지는 다음 단계로 미룬다.
constexpr int PATH_PLANS_PER_STEP = 10;
constexpr float PATH_REPLAN_DRIFT = 2.0f;
constexpr float PATH_POINT_REACHED = 1.2f;

void CrowdMover::addUnits(CrowdData& crowd, GroupData& groups, int kind, int group, float centerX, float centerZ, int count)
{
    if (count <= 0 || group < 0 || kind < 0 || kind >= UNIT_KIND_COUNT)
    {
        return;
    }

    ensureGroup(groups, group);
    if (countGroup(crowd, group) == 0)
    {
        setTarget(groups, group, centerX, centerZ);
    }

    const std::size_t first = crowd.x.size();
    for (int i = 0; i < count; ++i)
    {
        crowd.x.push_back(centerX);
        crowd.z.push_back(centerZ);
        // 흩어진 무리는 방향도 제각각이고, 대열은 도시 쪽(+X)을 본다.
        float heading = 1.5707963f;
        if (groups.scatter[group] != 0)
        {
            heading = hashUnit(group, static_cast<int>(first) + i) * 6.2831853f;
        }
        crowd.heading.push_back(heading);
        crowd.offsetX.push_back(0.0f);
        crowd.offsetZ.push_back(0.0f);
        crowd.kind.push_back(static_cast<std::uint8_t>(kind));
        crowd.group.push_back(group);
        crowd.moveX.push_back(0.0f);
        crowd.moveZ.push_back(0.0f);
        crowd.moveSpeed.push_back(0.0f);
        crowd.pace.push_back(0.0f);
        crowd.animPose.push_back(0);
        crowd.animPhase.push_back(0.0f);
        crowd.path.emplace_back();
        crowd.pathStep.push_back(0);
        crowd.pathGoalX.push_back(centerX);
        crowd.pathGoalZ.push_back(centerZ);
        agents.push(crowd.agent, kind, crowd.nextUid);
        ++crowd.nextUid;
    }

    arrange(crowd, groups, group);

    // 새 유닛은 생성 지점에서 자기 자리 위치로 나타난다.
    for (std::size_t i = first; i < crowd.x.size(); ++i)
    {
        crowd.x[i] = centerX + crowd.offsetX[i];
        crowd.z[i] = centerZ + crowd.offsetZ[i];
    }
}

int CrowdMover::removeUnits(CrowdData& crowd, GroupData& groups, int group, int count)
{
    int removed = 0;
    for (std::size_t i = crowd.x.size(); i > 0 && removed < count; --i)
    {
        if (crowd.group[i - 1] == group)
        {
            eraseAt(crowd, i - 1);
            ++removed;
        }
    }

    if (removed > 0)
    {
        arrange(crowd, groups, group);
    }
    return removed;
}

void CrowdMover::setTarget(GroupData& groups, int group, float x, float z)
{
    if (group < 0)
    {
        return;
    }
    ensureGroup(groups, group);
    groups.targetX[group] = x;
    groups.targetZ[group] = z;
}

void CrowdMover::setFormation(GroupData& groups, int group, float speed, float spacing, bool scatter)
{
    if (group < 0)
    {
        return;
    }
    ensureGroup(groups, group);
    groups.speed[group] = speed;
    groups.spacing[group] = spacing;
    groups.scatter[group] = static_cast<std::uint8_t>(scatter);
}

void CrowdMover::setSkill(GroupData& groups, int group, float skill)
{
    if (group < 0)
    {
        return;
    }
    ensureGroup(groups, group);
    groups.skill[group] = skill;
}

void CrowdMover::regroup(CrowdData& crowd, const GroupData& groups, int group)
{
    if (group >= 0 && group < static_cast<int>(groups.targetX.size()))
    {
        arrange(crowd, groups, group);
    }
}

void CrowdMover::removeDead(CrowdData& crowd)
{
    for (std::size_t i = crowd.x.size(); i > 0; --i)
    {
        const bool fights = crowd.kind[i - 1] <= UNIT_KIND_ZOMBIE;
        if (fights && crowd.agent.hp[i - 1] <= 0.0f)
        {
            eraseAt(crowd, i - 1);
        }
    }
}

void CrowdMover::update(CrowdData& crowd, const GroupData& groups, NavWorld& nav, float delta)
{
    int plans = PATH_PLANS_PER_STEP;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        // 추격이나 도주 중인 유닛은 대열 자리 대신 자기 목표점으로 간다.
        const int group = crowd.group[i];
        float goalX = groups.targetX[group] + crowd.offsetX[i];
        float goalZ = groups.targetZ[group] + crowd.offsetZ[i];
        float speed = groups.speed[group];
        if (crowd.moveSpeed[i] > 0.0f)
        {
            goalX = crowd.moveX[i];
            goalZ = crowd.moveZ[i];
            speed = crowd.moveSpeed[i];
        }
        // 목표가 건물 안이면 가장 가까운 바깥 자리를 목표로 삼는다.
        nav.pushOut(goalX, goalZ, UNIT_RADIUS);
        crowd.pace[i] = 0.0f;
        const float goalDx = goalX - crowd.x[i];
        const float goalDz = goalZ - crowd.z[i];
        if (goalDx * goalDx + goalDz * goalDz < 0.0025f || speed <= 0.0f || delta <= 0.0f)
        {
            continue;
        }

        float stepX = goalX;
        float stepZ = goalZ;
        steer(crowd, nav, i, goalX, goalZ, plans, stepX, stepZ);
        const float dx = stepX - crowd.x[i];
        const float dz = stepZ - crowd.z[i];
        const float distance = std::sqrt(dx * dx + dz * dz);
        if (distance < 0.05f)
        {
            continue;
        }

        const float step = std::min(distance, speed * delta);
        const float oldX = crowd.x[i];
        const float oldZ = crowd.z[i];
        crowd.x[i] += dx / distance * step;
        crowd.z[i] += dz / distance * step;
        nav.pushOut(crowd.x[i], crowd.z[i], UNIT_RADIUS);
        const float movedX = crowd.x[i] - oldX;
        const float movedZ = crowd.z[i] - oldZ;
        crowd.pace[i] = std::sqrt(movedX * movedX + movedZ * movedZ) / delta;
        crowd.heading[i] = std::atan2(dx, dz);
    }
}

void CrowdMover::steer(CrowdData& crowd, NavWorld& nav, std::size_t i, float goalX, float goalZ, int& plans,
    float& stepX, float& stepZ)
{
    std::vector<float>& path = crowd.path[i];
    const float driftX = goalX - crowd.pathGoalX[i];
    const float driftZ = goalZ - crowd.pathGoalZ[i];
    if (driftX * driftX + driftZ * driftZ > PATH_REPLAN_DRIFT * PATH_REPLAN_DRIFT || (path.empty() && plans > 0))
    {
        // 목표가 바뀌었으면 직선으로 갈 수 있는지 먼저 보고, 막혔을 때만 길을 찾는다.
        if (nav.lineClear(crowd.x[i], crowd.z[i], goalX, goalZ))
        {
            path.clear();
            crowd.pathGoalX[i] = goalX;
            crowd.pathGoalZ[i] = goalZ;
        }
        else if (plans > 0)
        {
            --plans;
            crowd.pathStep[i] = 0;
            crowd.pathGoalX[i] = goalX;
            crowd.pathGoalZ[i] = goalZ;
            if (!nav.findPath(crowd.x[i], crowd.z[i], goalX, goalZ, path))
            {
                path.clear();
            }
        }
    }

    const int points = static_cast<int>(path.size() / 2);
    int& at = crowd.pathStep[i];
    while (at < points)
    {
        const float wx = path[static_cast<std::size_t>(at) * 2];
        const float wz = path[static_cast<std::size_t>(at) * 2 + 1];
        const float dx = wx - crowd.x[i];
        const float dz = wz - crowd.z[i];
        if (dx * dx + dz * dz > PATH_POINT_REACHED * PATH_POINT_REACHED)
        {
            break;
        }
        ++at;
    }
    if (at >= points)
    {
        return;
    }
    stepX = path[static_cast<std::size_t>(at) * 2];
    stepZ = path[static_cast<std::size_t>(at) * 2 + 1];
}

int CrowdMover::countGroup(const CrowdData& crowd, int group) const
{
    return static_cast<int>(std::count(crowd.group.begin(), crowd.group.end(), group));
}

bool CrowdMover::isMoving(const CrowdData& crowd, const GroupData& groups, const NavWorld& nav, int group) const
{
    if (group < 0 || group >= static_cast<int>(groups.targetX.size()))
    {
        return false;
    }

    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (crowd.group[i] != group)
        {
            continue;
        }
        // 자기 목표점을 따르는 유닛(분대가 자리를 맡긴 병사 등)은 그 목표점으로 판단한다.
        float goalX = groups.targetX[group] + crowd.offsetX[i];
        float goalZ = groups.targetZ[group] + crowd.offsetZ[i];
        if (crowd.moveSpeed[i] > 0.0f)
        {
            goalX = crowd.moveX[i];
            goalZ = crowd.moveZ[i];
        }
        nav.pushOut(goalX, goalZ, UNIT_RADIUS);
        const float dx = goalX - crowd.x[i];
        const float dz = goalZ - crowd.z[i];
        if (dx * dx + dz * dz > 0.25f)
        {
            return true;
        }
    }
    return false;
}

bool CrowdMover::findCenter(const CrowdData& crowd, int group, float& centerX, float& centerZ) const
{
    double sumX = 0.0;
    double sumZ = 0.0;
    int count = 0;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (crowd.group[i] == group)
        {
            sumX += crowd.x[i];
            sumZ += crowd.z[i];
            ++count;
        }
    }

    if (count == 0)
    {
        return false;
    }
    centerX = static_cast<float>(sumX / count);
    centerZ = static_cast<float>(sumZ / count);
    return true;
}

void CrowdMover::ensureGroup(GroupData& groups, int group)
{
    const std::size_t needed = static_cast<std::size_t>(group) + 1;
    if (groups.targetX.size() >= needed)
    {
        return;
    }
    groups.targetX.resize(needed, 0.0f);
    groups.targetZ.resize(needed, 0.0f);
    groups.speed.resize(needed, 0.0f);
    groups.spacing.resize(needed, 1.5f);
    groups.scatter.resize(needed, 0);
    groups.skill.resize(needed, 1.0f);
}

void CrowdMover::arrange(CrowdData& crowd, const GroupData& groups, int group)
{
    const int count = countGroup(crowd, group);
    if (count == 0)
    {
        return;
    }

    const int columns = static_cast<int>(std::ceil(std::sqrt(static_cast<float>(count))));
    const int rows = (count + columns - 1) / columns;
    const float spacing = groups.spacing[group];
    const bool scatter = groups.scatter[group] != 0;

    int slot = 0;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (crowd.group[i] != group)
        {
            continue;
        }

        float offsetX = (slot % columns - (columns - 1) * 0.5f) * spacing;
        float offsetZ = (slot / columns - (rows - 1) * 0.5f) * spacing;
        if (scatter)
        {
            offsetX += (hashUnit(group, slot * 2) - 0.5f) * spacing * 0.9f;
            offsetZ += (hashUnit(group, slot * 2 + 1) - 0.5f) * spacing * 0.9f;
        }
        crowd.offsetX[i] = offsetX;
        crowd.offsetZ[i] = offsetZ;
        ++slot;
    }
}

void CrowdMover::eraseAt(CrowdData& crowd, std::size_t index)
{
    moveLastTo(crowd.x, index);
    moveLastTo(crowd.z, index);
    moveLastTo(crowd.heading, index);
    moveLastTo(crowd.offsetX, index);
    moveLastTo(crowd.offsetZ, index);
    moveLastTo(crowd.kind, index);
    moveLastTo(crowd.group, index);
    moveLastTo(crowd.moveX, index);
    moveLastTo(crowd.moveZ, index);
    moveLastTo(crowd.moveSpeed, index);
    moveLastTo(crowd.pace, index);
    moveLastTo(crowd.animPose, index);
    moveLastTo(crowd.animPhase, index);
    crowd.path[index] = std::move(crowd.path.back());
    crowd.path.pop_back();
    moveLastTo(crowd.pathStep, index);
    moveLastTo(crowd.pathGoalX, index);
    moveLastTo(crowd.pathGoalZ, index);
    agents.moveLast(crowd.agent, index);
}

float CrowdMover::hashUnit(int a, int b) const
{
    std::uint32_t h = static_cast<std::uint32_t>(a) * 73856093u ^ static_cast<std::uint32_t>(b) * 19349663u;
    h ^= h >> 13;
    h *= 0x5bd1e995u;
    h ^= h >> 15;
    return static_cast<float>(h & 0xFFFFu) / 65535.0f;
}
