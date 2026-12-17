#include "crowd_mover.hpp"

#include <algorithm>
#include <cmath>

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
        const float heading = groups.scatter[group] != 0
            ? hashUnit(group, static_cast<int>(first) + i) * 6.2831853f
            : 1.5707963f;
        crowd.heading.push_back(heading);
        crowd.offsetX.push_back(0.0f);
        crowd.offsetZ.push_back(0.0f);
        crowd.kind.push_back(static_cast<std::uint8_t>(kind));
        crowd.group.push_back(group);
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
    groups.scatter[group] = scatter ? 1 : 0;
}

void CrowdMover::update(CrowdData& crowd, const GroupData& groups, float delta)
{
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const int group = crowd.group[i];
        const float dx = groups.targetX[group] + crowd.offsetX[i] - crowd.x[i];
        const float dz = groups.targetZ[group] + crowd.offsetZ[i] - crowd.z[i];
        const float distance = std::sqrt(dx * dx + dz * dz);
        if (distance < 0.05f || groups.speed[group] <= 0.0f)
        {
            continue;
        }

        const float step = std::min(distance, groups.speed[group] * delta);
        crowd.x[i] += dx / distance * step;
        crowd.z[i] += dz / distance * step;
        crowd.heading[i] = std::atan2(dx, dz);
    }
}

int CrowdMover::countGroup(const CrowdData& crowd, int group) const
{
    return static_cast<int>(std::count(crowd.group.begin(), crowd.group.end(), group));
}

bool CrowdMover::isMoving(const CrowdData& crowd, const GroupData& groups, int group) const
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
        const float dx = groups.targetX[group] + crowd.offsetX[i] - crowd.x[i];
        const float dz = groups.targetZ[group] + crowd.offsetZ[i] - crowd.z[i];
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
    // 순서는 의미가 없으므로 마지막 유닛을 빈자리로 옮긴다.
    const std::size_t last = crowd.x.size() - 1;
    crowd.x[index] = crowd.x[last];
    crowd.z[index] = crowd.z[last];
    crowd.heading[index] = crowd.heading[last];
    crowd.offsetX[index] = crowd.offsetX[last];
    crowd.offsetZ[index] = crowd.offsetZ[last];
    crowd.kind[index] = crowd.kind[last];
    crowd.group[index] = crowd.group[last];

    crowd.x.pop_back();
    crowd.z.pop_back();
    crowd.heading.pop_back();
    crowd.offsetX.pop_back();
    crowd.offsetZ.pop_back();
    crowd.kind.pop_back();
    crowd.group.pop_back();
}

float CrowdMover::hashUnit(int a, int b) const
{
    std::uint32_t h = static_cast<std::uint32_t>(a) * 73856093u ^ static_cast<std::uint32_t>(b) * 19349663u;
    h ^= h >> 13;
    h *= 0x5bd1e995u;
    h ^= h >> 15;
    return static_cast<float>(h & 0xFFFFu) / 65535.0f;
}
