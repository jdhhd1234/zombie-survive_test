#include "squad_commander.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void SquadCommander::setEnabled(bool value)
{
    enabled = value;
}

void SquadCommander::brief(CrowdData& crowd, const GroupData& groups, int group)
{
    if (group < 0 || group >= static_cast<int>(groups.targetX.size()))
    {
        return;
    }
    ensureGroup(groups.targetX.size());
    setMission(group, MISSION_ADVANCE, groups.targetX[group], groups.targetZ[group]);
    command.scale[group] = 1.0f;
    command.depth[group] = 1.0f;
    command.recentLosses[group] = 0.0f;
    command.decisionTimer[group] = COMMAND_INTERVAL;
    ++command.orderId[group];
    command.missionOrderId[group] = command.orderId[group];
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (crowd.group[i] == group && crowd.kind[i] <= UNIT_KIND_ENGINEER)
        {
            writeOrder(crowd.agent, i, group);
        }
    }
}

void SquadCommander::update(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch,
    const CombatReport& report, float delta)
{
    ensureGroup(groups.targetX.size());
    const float fade = std::max(0.0f, 1.0f - delta / LOSS_MEMORY);
    for (std::size_t g = 0; g < command.mission.size(); ++g)
    {
        command.recentLosses[g] = command.recentLosses[g] * fade + static_cast<float>(report.deaths[g]);
        command.missionTime[g] += delta;
        command.decisionTimer[g] -= delta;
    }
    measureReach(crowd, scratch, report);
    if (!enabled)
    {
        return;
    }

    // 무전기가 말할 수 있는 분대만 지휘를 받는다. 무전이 끊기면 지휘 AI는 보지도 말하지도 못한다.
    for (const int holder : scratch.radioHolders)
    {
        const std::size_t h = static_cast<std::size_t>(holder);
        const int group = crowd.group[h];
        if (crowd.agent.hp[h] <= 0.0f || command.decisionTimer[group] > 0.0f)
        {
            continue;
        }
        command.decisionTimer[group] = COMMAND_INTERVAL;

        CommandPicture picture{};
        if (!assess(crowd, scratch, holder, picture))
        {
            continue;
        }
        const std::uint8_t before = command.mission[group];
        decide(groups, report, group, picture);
        ++command.orderId[group];
        if (command.mission[group] != before)
        {
            command.missionOrderId[group] = command.orderId[group];
        }
        writeOrder(crowd.agent, h, group);
    }
}

int SquadCommander::getMission(int group) const
{
    if (group < 0 || group >= static_cast<int>(command.mission.size()))
    {
        return MISSION_ADVANCE;
    }
    return command.mission[group];
}

float SquadCommander::getOrderReach(int group) const
{
    if (group < 0 || group >= static_cast<int>(command.reach.size()))
    {
        return 0.0f;
    }
    return command.reach[group];
}

void SquadCommander::ensureGroup(std::size_t groupCount)
{
    if (command.mission.size() >= groupCount)
    {
        return;
    }
    command.mission.resize(groupCount, MISSION_ADVANCE);
    command.orderId.resize(groupCount, 0);
    command.missionOrderId.resize(groupCount, 0);
    command.pointX.resize(groupCount, 0.0f);
    command.pointZ.resize(groupCount, 0.0f);
    command.scale.resize(groupCount, 1.0f);
    command.depth.resize(groupCount, 1.0f);
    command.bearing.resize(groupCount, 0.0f);
    command.missionTime.resize(groupCount, 0.0f);
    command.decisionTimer.resize(groupCount, 0.0f);
    command.recentLosses.resize(groupCount, 0.0f);
    command.known.resize(groupCount, 0);
    command.reach.resize(groupCount, 0.0f);
}

bool SquadCommander::assess(const CrowdData& crowd, const CombatScratch& scratch, int holder,
    CommandPicture& picture)
{
    const AgentData& agent = crowd.agent;
    const std::size_t h = static_cast<std::size_t>(holder);
    const int group = crowd.group[h];
    const int net = scratch.component[h];
    if (net < 0)
    {
        return false;
    }

    // 무전기 병사와 이어진 분대원만 보고할 수 있다.
    double sumX = 0.0;
    double sumZ = 0.0;
    picture.netSize = 0;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isSoldier[i] != 0 && agent.hp[i] > 0.0f && crowd.group[i] == group
            && scratch.component[i] == net)
        {
            sumX += crowd.x[i];
            sumZ += crowd.z[i];
            ++picture.netSize;
        }
    }
    if (picture.netSize == 0)
    {
        return false;
    }
    picture.centerX = static_cast<float>(sumX / picture.netSize);
    picture.centerZ = static_cast<float>(sumZ / picture.netSize);

    // 보고된 좀비 위치(병사들이 아는 접촉)를 모은다.
    ++stamp;
    seen.resize(crowd.x.size(), 0);
    const float sightSq = COMMAND_SIGHT * COMMAND_SIGHT;
    double zombieX = 0.0;
    double zombieZ = 0.0;
    picture.known = 0;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isSoldier[i] == 0 || agent.hp[i] <= 0.0f || crowd.group[i] != group
            || scratch.component[i] != net)
        {
            continue;
        }
        for (int k = 0; k < CONTACT_SLOTS; ++k)
        {
            const std::uint32_t uid = agent.contactUid[i * CONTACT_SLOTS + static_cast<std::size_t>(k)];
            if (uid == NO_UID || uid >= scratch.uidIndex.size() || scratch.uidIndex[uid] < 0)
            {
                continue;
            }
            const std::size_t j = static_cast<std::size_t>(scratch.uidIndex[uid]);
            const float dx = crowd.x[j] - picture.centerX;
            const float dz = crowd.z[j] - picture.centerZ;
            if (seen[j] == stamp || scratch.isZombie[j] == 0 || agent.hp[j] <= 0.0f || dx * dx + dz * dz > sightSq)
            {
                continue;
            }
            seen[j] = stamp;
            zombieX += crowd.x[j];
            zombieZ += crowd.z[j];
            ++picture.known;
        }
    }

    picture.bearing = command.bearing[group];
    picture.front = 0.0f;
    picture.frontSlot = 0.0f;
    if (picture.known == 0)
    {
        return true;
    }
    picture.bearing = std::atan2(static_cast<float>(zombieX / picture.known) - picture.centerX,
        static_cast<float>(zombieZ / picture.known) - picture.centerZ);

    // 위협 쪽으로 가장 앞선 병사와 가장 앞선 대열 자리. 횡대 전개의 기준이다.
    const float aheadX = std::sin(picture.bearing);
    const float aheadZ = std::cos(picture.bearing);
    bool first = true;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isSoldier[i] == 0 || crowd.group[i] != group || scratch.component[i] != net)
        {
            continue;
        }
        const float dx = crowd.x[i] - picture.centerX;
        const float dz = crowd.z[i] - picture.centerZ;
        const float slot = crowd.offsetX[i] * aheadX + crowd.offsetZ[i] * aheadZ;
        if (first || dx * aheadX + dz * aheadZ > picture.front)
        {
            picture.front = dx * aheadX + dz * aheadZ;
        }
        if (first || slot > picture.frontSlot)
        {
            picture.frontSlot = slot;
        }
        first = false;
    }
    return true;
}

void SquadCommander::decide(const GroupData& groups, const CombatReport& report, int group,
    const CommandPicture& picture)
{
    const int members = report.members[group];
    if (members == 0)
    {
        return;
    }
    const float panicShare = static_cast<float>(report.panicking[group]) / static_cast<float>(members);
    const float losses = command.recentLosses[group];
    const float lossShare = losses / (static_cast<float>(members) + losses);
    const int fighters = std::max(1, members - report.panicking[group]);
    const float ratio = static_cast<float>(picture.known) / static_cast<float>(fighters);
    const std::uint8_t mission = command.mission[group];
    const float time = command.missionTime[group];

    // 빽빽한 분대는 벌려 서야 모두 쏠 수 있으므로 일찍 멈춘다. 이미 벌려 선 분대는 더 다가가 싸운다.
    float holdRatio = HOLD_RATIO;
    if (groups.spacing[group] < DEPLOY_SPACING)
    {
        holdRatio = DENSE_HOLD_RATIO;
    }
    const bool breaking = panicShare >= WITHDRAW_PANIC || lossShare >= WITHDRAW_LOSS;
    if (breaking && mission != MISSION_WITHDRAW && picture.known > 0)
    {
        // 무너지기 시작하면 위협 반대쪽으로 물러나 다시 모인다.
        setMission(group, MISSION_WITHDRAW, picture.centerX - std::sin(picture.bearing) * WITHDRAW_DISTANCE,
            picture.centerZ - std::cos(picture.bearing) * WITHDRAW_DISTANCE);
    }
    else if (mission == MISSION_WITHDRAW)
    {
        if (time >= WITHDRAW_MIN_TIME && panicShare <= RALLY_PANIC && ratio < holdRatio * ADVANCE_SHARE)
        {
            deployLine(groups, group, picture);
        }
    }
    else if (mission == MISSION_ADVANCE && ratio >= holdRatio)
    {
        // 위협이 많이 보이면 더 밀고 들어가지 않는다.
        deployLine(groups, group, picture);
    }
    else if (mission == MISSION_HOLD && ratio < holdRatio * ADVANCE_SHARE && time >= HOLD_MIN_TIME)
    {
        setMission(group, MISSION_ADVANCE, groups.targetX[group], groups.targetZ[group]);
    }
    if (command.mission[group] == MISSION_ADVANCE)
    {
        command.pointX[group] = groups.targetX[group];
        command.pointZ[group] = groups.targetZ[group];
    }

    command.scale[group] = 1.0f;
    if (picture.known > 0)
    {
        command.scale[group] = std::max(1.0f, DEPLOY_SPACING / std::max(0.1f, groups.spacing[group]));
    }
    command.bearing[group] = picture.bearing;
    command.known[group] = picture.known;
}

void SquadCommander::deployLine(const GroupData& groups, int group, const CommandPicture& picture)
{
    // 앞줄은 그 자리에 서고, 뒷줄은 앞으로 다가와 옆으로 벌려 선다(횡대 전개). 그래야 모두가 사거리 안에서 쏜다.
    const float depth = std::min(1.0f, DEPTH_GAP / std::max(0.1f, groups.spacing[group]));
    const float shift = picture.front - picture.frontSlot * depth;
    setMission(group, MISSION_HOLD, picture.centerX + std::sin(picture.bearing) * shift,
        picture.centerZ + std::cos(picture.bearing) * shift);
    command.depth[group] = depth;
}

void SquadCommander::setMission(int group, std::uint8_t mission, float x, float z)
{
    command.mission[group] = mission;
    command.pointX[group] = x;
    command.pointZ[group] = z;
    command.missionTime[group] = 0.0f;
}

void SquadCommander::writeOrder(AgentData& agent, std::size_t unit, int group)
{
    agent.orderId[unit] = command.orderId[group];
    agent.orderMission[unit] = command.mission[group];
    agent.orderX[unit] = command.pointX[group];
    agent.orderZ[unit] = command.pointZ[group];
    agent.orderScale[unit] = command.scale[group];
    agent.orderDepth[unit] = command.depth[group];
    agent.orderBearing[unit] = command.bearing[group];
}

void SquadCommander::measureReach(const CrowdData& crowd, const CombatScratch& scratch, const CombatReport& report)
{
    reached.assign(command.mission.size(), 0);
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const int group = crowd.group[i];
        if (scratch.isSoldier[i] != 0 && crowd.agent.hp[i] > 0.0f
            && crowd.agent.orderId[i] >= command.missionOrderId[group])
        {
            ++reached[group];
        }
    }
    for (std::size_t g = 0; g < command.reach.size(); ++g)
    {
        command.reach[g] = 0.0f;
        if (report.members[g] > 0)
        {
            command.reach[g] = static_cast<float>(reached[g]) / static_cast<float>(report.members[g]);
        }
    }
}
