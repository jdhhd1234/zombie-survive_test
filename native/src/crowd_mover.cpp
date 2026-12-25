#include "crowd_mover.hpp"
#include "ai/combat_tuning.hpp"

#include <algorithm>
#include <cmath>
#include <utility>

// 한 이동 단계에 새로 만드는 경로 수. 나머지는 다음 단계로 미룬다.
constexpr int PATH_PLANS_PER_STEP = 10;
constexpr std::uint64_t PATH_CELLS_PER_STEP = 12000; // 이만큼 뒤졌으면 남은 계획 수와 상관없이 미룬다
constexpr int SHORT_PLANS_PER_STEP = 60; // 흐름장이 목적지 앞까지 데려온 좀비의 짧은 경로 수
constexpr float PATH_REPLAN_DRIFT = 2.0f;
constexpr float FLOW_DROP_DRIFT = 8.0f;  // 목표가 이만큼 옮겨 가면 가던 점도 버린다
constexpr int PATH_DIRECT = 1;           // 경로가 비었고 pathStep이 이 값이면 목표까지 곧게 갈 수 있다
constexpr std::uint32_t DIRECT_RECHECK = 16; // 밀려서 벽 뒤로 갔을 수 있어 이 단계마다 다시 본다
constexpr float PATH_POINT_REACHED = 1.2f;
constexpr float STALL_TIME = 1.5f;  // 이만큼 못 움직이면 옆으로 비켜 길을 다시 찾는다
constexpr float STALL_PACE = 0.1f;  // 가려는 속도에 대한 비율. 이보다 느리면 못 움직인 것으로 본다
constexpr float STALL_NUDGE = 0.25f;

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
        crowd.stall.push_back(0.0f);
        crowd.altitude.push_back(0.0f);
        crowd.unsettled.push_back(WAKE_TIME); // 겹쳐 태어난 유닛이 떨어질 때까지 깨워 둔다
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

void CrowdMover::startOrder(CrowdData& crowd, int group)
{
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (crowd.group[i] == group && crowd.kind[i] < UNIT_KIND_ZOMBIE)
        {
            crowd.agent.order[i] = ORDER_PATIENCE;
            crowd.moveSpeed[i] = 0.0f; // 제자리 사격을 바로 푼다
        }
    }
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
        if (crowd.agent.hp[i - 1] <= 0.0f)
        {
            eraseAt(crowd, i - 1);
        }
    }
}

void CrowdMover::update(CrowdData& crowd, const GroupData& groups, const CohesionData& cohesion,
    const BodyCollider& bodies, NavWorld& nav, float delta, Profiler& profiler)
{
    int plans = PATH_PLANS_PER_STEP;
    int shortPlans = SHORT_PLANS_PER_STEP;
    flows.begin(nav);
    ++tick;
    const std::uint64_t searchedBefore = nav.getSearched();
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        // 추격이나 도주 중인 유닛은 대열 자리 대신 자기 목표점으로 간다.
        const int group = crowd.group[i];
        float goalX = groups.targetX[group] + crowd.offsetX[i];
        float goalZ = groups.targetZ[group] + crowd.offsetZ[i];
        float speed = groups.speed[group] * cohesion.paceScale[i];
        if (crowd.moveSpeed[i] > 0.0f)
        {
            goalX = crowd.moveX[i];
            goalZ = crowd.moveZ[i];
            speed = crowd.moveSpeed[i];
        }
        if (crowd.kind[i] == UNIT_KIND_FLYBAT)
        {
            fly(crowd, nav, i, goalX, goalZ, speed, delta);
            continue;
        }
        // 목표가 건물이나 전차 안이면 가장 가까운 바깥 자리를 목표로 삼는다.
        bodies.pushFromBodies(nav, goalX, goalZ);
        nav.pushOut(goalX, goalZ, UNIT_RADIUS);
        const float lastPace = crowd.pace[i];
        crowd.pace[i] = 0.0f;
        float goalDx = goalX - crowd.x[i];
        float goalDz = goalZ - crowd.z[i];
        float goalSq = goalDx * goalDx + goalDz * goalDz;
        const bool nearGoal = goalSq < PERSONAL_SPACE * PERSONAL_SPACE;
        const bool crowded = cohesion.pushX[i] != 0.0f || cohesion.pushZ[i] != 0.0f;
        // 자기 자리 앞에서는 비키지 않고 들어간다. 자리가 겹친 병사와 멈춰 싸우는 병사는 끝까지 비킨다.
        if (crowded && (!nearGoal || cohesion.sharedGoal[i] != 0 || crowd.moveSpeed[i] > 0.0f))
        {
            crowd.x[i] += cohesion.pushX[i] * PUSH_SPEED * delta;
            crowd.z[i] += cohesion.pushZ[i] * PUSH_SPEED * delta;
            nav.pushOut(crowd.x[i], crowd.z[i], UNIT_RADIUS);
            if (nearGoal)
            {
                continue;
            }
            goalDx = goalX - crowd.x[i];
            goalDz = goalZ - crowd.z[i];
            goalSq = goalDx * goalDx + goalDz * goalDz;
        }
        if (goalSq < 0.0025f || speed <= 0.0f || delta <= 0.0f)
        {
            continue;
        }

        float stepX = goalX;
        float stepZ = goalZ;
        if (nav.getSearched() - searchedBefore > PATH_CELLS_PER_STEP)
        {
            plans = 0;
            shortPlans = 0;
        }
        if (lastPace > speed * STALL_PACE)
        {
            crowd.stall[i] = 0.0f;
        }
        crowd.stall[i] += delta;
        if (crowd.stall[i] > STALL_TIME && plans > 0)
        {
            // 동료에게 밀려 경로에서 벗어났거나 기둥에 정면으로 걸린 유닛이다.
            crowd.stall[i] = 0.0f;
            crowd.path[i].clear();
            crowd.pathStep[i] = 0;
            const float side = static_cast<float>(crowd.agent.uid[i] % 2u) * 2.0f - 1.0f;
            const float shrink = STALL_NUDGE * side / std::max(std::sqrt(goalSq), 0.001f);
            crowd.x[i] -= goalDz * shrink;
            crowd.z[i] += goalDx * shrink;
            nav.pushOut(crowd.x[i], crowd.z[i], UNIT_RADIUS);
        }
        if (KIND_IS_ZOMBIE[crowd.kind[i]])
        {
            steerByFlow(crowd, nav, i, goalX, goalZ, shortPlans, stepX, stepZ, profiler);
        }
        else
        {
            steer(crowd, cohesion, nav, i, goalX, goalZ, plans, stepX, stepZ, profiler);
        }
        bodies.detour(crowd.x[i], crowd.z[i], stepX, stepZ);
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

void CrowdMover::fly(CrowdData& crowd, const NavWorld& nav, std::size_t i, float goalX, float goalZ, float speed,
    float delta) const
{
    const float dx = goalX - crowd.x[i];
    const float dz = goalZ - crowd.z[i];
    const float distance = std::sqrt(dx * dx + dz * dz);
    // 쫓는 중이고 물 준비가 됐으면 내려가고, 문 다음에는 다시 떠오른다.
    float goalHeight = FLY_HEIGHT;
    if (crowd.moveSpeed[i] > 0.0f && distance < FLY_SWOOP_RANGE && crowd.agent.cooldown[i] < 0.6f)
    {
        goalHeight = 1.0f;
    }
    float& height = crowd.altitude[i];
    crowd.pace[i] = 0.0f;
    float step = std::min(distance, speed * delta);
    if (distance > 0.05f && step > 0.0f)
    {
        // 앞의 지붕보다 낮으면 멈춰서 먼저 올라간다.
        const float ahead = std::min(distance, FLY_CLEARANCE);
        const float roof = nav.heightAt(crowd.x[i] + dx / distance * ahead, crowd.z[i] + dz / distance * ahead);
        if (roof > 0.0f && height < roof)
        {
            step = 0.0f;
        }
        crowd.x[i] += dx / distance * step;
        crowd.z[i] += dz / distance * step;
        crowd.pace[i] = step / delta;
        crowd.heading[i] = std::atan2(dx, dz);
        if (roof > 0.0f)
        {
            goalHeight = std::max(goalHeight, roof + FLY_CLEARANCE);
        }
    }
    const float below = nav.heightAt(crowd.x[i], crowd.z[i]);
    if (below > 0.0f)
    {
        goalHeight = std::max(goalHeight, below + FLY_CLEARANCE);
    }
    const float climb = FLY_CLIMB * delta;
    height += std::clamp(goalHeight - height, -climb, climb);
}

int CrowdMover::mutate(CrowdData& crowd, int group, int kind, int count)
{
    std::vector<std::size_t> members;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (crowd.group[i] == group && crowd.kind[i] == UNIT_KIND_ZOMBIE)
        {
            members.push_back(i);
        }
    }
    const std::size_t wanted = std::min(members.size(), static_cast<std::size_t>(std::max(count, 0)));
    for (std::size_t n = 0; n < wanted; ++n)
    {
        // 한곳에 몰리지 않게 무리 전체에서 고르게 뽑는다.
        const std::size_t unit = members[(n * 2 + 1) * members.size() / (wanted * 2)];
        crowd.kind[unit] = static_cast<std::uint8_t>(kind);
        crowd.agent.hp[unit] = KIND_TRAITS[static_cast<std::size_t>(kind)].hp;
        if (kind == UNIT_KIND_FLYBAT)
        {
            crowd.altitude[unit] = FLY_HEIGHT;
        }
    }
    return static_cast<int>(wanted);
}

void CrowdMover::steer(CrowdData& crowd, const CohesionData& cohesion, NavWorld& nav, std::size_t i, float goalX,
    float goalZ, int& plans, float& stepX, float& stepZ, Profiler& profiler)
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
            const double pathStart = profiler.start();
            if (!nav.findPath(crowd.x[i], crowd.z[i], goalX, goalZ, path))
            {
                path.clear();
            }
            profiler.stop(PROFILE_PATH, pathStart);
            profiler.tally(TALLY_PATHS, 1);
        }
    }

    const int points = static_cast<int>(path.size() / 2);
    int& at = crowd.pathStep[i];
    while (at < points)
    {
        float wx = path[static_cast<std::size_t>(at) * 2];
        float wz = path[static_cast<std::size_t>(at) * 2 + 1];
        // 마지막 점은 이미 대형의 자기 자리다.
        if (at < points - 1)
        {
            shiftToLane(crowd, cohesion, nav, i, at, wx, wz);
        }
        const float dx = wx - crowd.x[i];
        const float dz = wz - crowd.z[i];
        if (dx * dx + dz * dz > PATH_POINT_REACHED * PATH_POINT_REACHED)
        {
            stepX = wx;
            stepZ = wz;
            return;
        }
        ++at;
    }
}

void CrowdMover::steerByFlow(CrowdData& crowd, NavWorld& nav, std::size_t i, float goalX, float goalZ, int& plans,
    float& stepX, float& stepZ, Profiler& profiler)
{
    std::vector<float>& path = crowd.path[i];
    int& at = crowd.pathStep[i];
    // 닿은 점은 지나간다.
    while (static_cast<std::size_t>(at) * 2 < path.size())
    {
        const float dx = path[static_cast<std::size_t>(at) * 2] - crowd.x[i];
        const float dz = path[static_cast<std::size_t>(at) * 2 + 1] - crowd.z[i];
        if (dx * dx + dz * dz > PATH_POINT_REACHED * PATH_POINT_REACHED)
        {
            break;
        }
        ++at;
        if (static_cast<std::size_t>(at) * 2 >= path.size())
        {
            path.clear();
            at = 0;
        }
    }

    const float driftX = goalX - crowd.pathGoalX[i];
    const float driftZ = goalZ - crowd.pathGoalZ[i];
    const float driftSq = driftX * driftX + driftZ * driftZ;
    const bool drifted = driftSq > PATH_REPLAN_DRIFT * PATH_REPLAN_DRIFT;
    const bool recheck = (crowd.agent.uid[i] + tick) % DIRECT_RECHECK == 0;
    if (path.empty() && at == PATH_DIRECT && !drifted && !recheck)
    {
        return;
    }
    if (drifted || path.empty())
    {
        crowd.pathGoalX[i] = goalX;
        crowd.pathGoalZ[i] = goalZ;
        if (nav.lineClear(crowd.x[i], crowd.z[i], goalX, goalZ))
        {
            path.clear();
            at = PATH_DIRECT;
            return;
        }
        if (driftSq > FLOW_DROP_DRIFT * FLOW_DROP_DRIFT)
        {
            path.clear();
        }
    }
    if (path.empty())
    {
        at = 0;
        float nextX = 0.0f;
        float nextZ = 0.0f;
        const double aimStart = profiler.start();
        const int answer = flows.aim(nav, crowd.x[i], crowd.z[i], goalX, goalZ, nextX, nextZ);
        profiler.stop(PROFILE_PATH, aimStart);
        profiler.tally(TALLY_PATHS, 1);
        if (answer == FLOW_FOUND)
        {
            path.push_back(nextX);
            path.push_back(nextZ);
        }
        else if (answer == FLOW_NONE && plans > 0)
        {
            --plans;
            const double pathStart = profiler.start();
            if (!nav.findPath(crowd.x[i], crowd.z[i], goalX, goalZ, path))
            {
                path.clear();
            }
            profiler.stop(PROFILE_PATH, pathStart);
            profiler.tally(TALLY_PATHS, 1);
        }
    }
    if (!path.empty())
    {
        stepX = path[static_cast<std::size_t>(at) * 2];
        stepZ = path[static_cast<std::size_t>(at) * 2 + 1];
    }
}

void CrowdMover::shiftToLane(const CrowdData& crowd, const CohesionData& cohesion, const NavWorld& nav, std::size_t i,
    int at, float& pointX, float& pointZ) const
{
    if (cohesion.laneX[i] == 0.0f && cohesion.laneZ[i] == 0.0f)
    {
        return;
    }
    const std::vector<float>& path = crowd.path[i];
    const float nextX = path[static_cast<std::size_t>(at) * 2 + 2];
    const float nextZ = path[static_cast<std::size_t>(at) * 2 + 3];
    const float laneX = pointX + cohesion.laneX[i];
    const float laneZ = pointZ + cohesion.laneZ[i];
    if (!nav.isBlocked(laneX, laneZ) && nav.lineClear(crowd.x[i], crowd.z[i], laneX, laneZ)
        && nav.lineClear(laneX, laneZ, nextX, nextZ))
    {
        pointX = laneX;
        pointZ = laneZ;
    }
}

int CrowdMover::countGroup(const CrowdData& crowd, int group) const
{
    return static_cast<int>(std::count(crowd.group.begin(), crowd.group.end(), group));
}

bool CrowdMover::isMoving(const CrowdData& crowd, const GroupData& groups, const BodyCollider& bodies,
    const NavWorld& nav, int group) const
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
        bodies.pushFromBodies(nav, goalX, goalZ);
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
    moveLastTo(crowd.stall, index);
    moveLastTo(crowd.altitude, index);
    moveLastTo(crowd.unsettled, index);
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
