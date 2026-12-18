#include "fire_teams.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void FireTeams::organize(CrowdData& crowd, CombatScratch& scratch, const std::vector<SquadState>& squads)
{
    scratch.teamRank.assign(crowd.x.size(), 0);
    scratch.teams.resize(scratch.roster.size());
    for (std::size_t g = 0; g < scratch.roster.size(); ++g)
    {
        if (scratch.roster[g].empty())
        {
            scratch.teams[g].clear();
            continue;
        }
        assignTeams(crowd, scratch.roster[g]);
        planGroup(crowd, scratch, squads[g], static_cast<int>(g));
    }
}

void FireTeams::slotOf(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier, float& x,
    float& z, float& pace) const
{
    const std::size_t group = static_cast<std::size_t>(crowd.group[soldier]);
    const TeamPlan& plan = scratch.teams[group][crowd.agent.team[soldier]];
    const int rank = scratch.teamRank[soldier];
    if (rank == 0)
    {
        x = plan.goalX;
        z = plan.goalZ;
        pace = LEADER_PACE;
        return;
    }

    // 쐐기 대형: 순번이 홀수면 왼쪽, 짝수면 오른쪽으로 한 줄씩 뒤로 벌어진다.
    const float column = static_cast<float>((rank + 1) / 2);
    float side = column * MEMBER_SIDE;
    if (rank % 2 == 1)
    {
        side = -side;
    }
    const std::uint32_t uid = crowd.agent.uid[soldier];
    const float back = column * MEMBER_BACK;
    const std::size_t leader = static_cast<std::size_t>(plan.leader);
    const float leaderDx = plan.goalX - crowd.x[leader];
    const float leaderDz = plan.goalZ - crowd.z[leader];

    // 조장이 가는 중이면 조장을 기준으로 따라가고, 멈췄으면 조의 지점 둘레에 선다.
    float baseX = plan.goalX;
    float baseZ = plan.goalZ;
    float heading = plan.facing;
    if (leaderDx * leaderDx + leaderDz * leaderDz > LEADER_MOVING * LEADER_MOVING)
    {
        baseX = crowd.x[leader];
        baseZ = crowd.z[leader];
        heading = crowd.heading[leader];
    }
    const float aheadX = std::sin(heading);
    const float aheadZ = std::cos(heading);
    const float rightX = std::cos(heading);
    const float rightZ = -std::sin(heading);
    x = baseX + rightX * side - aheadX * back + (hashUid(uid, 3u) - 0.5f) * 2.0f * MEMBER_JITTER;
    z = baseZ + rightZ * side - aheadZ * back + (hashUid(uid, 4u) - 0.5f) * 2.0f * MEMBER_JITTER;

    pace = FOLLOWER_PACE_MIN + FOLLOWER_PACE_SPREAD * hashUid(uid, 5u);
    const float dx = x - crowd.x[soldier];
    const float dz = z - crowd.z[soldier];
    if (dx * dx + dz * dz > CATCH_UP_DISTANCE * CATCH_UP_DISTANCE)
    {
        pace *= CATCH_UP_PACE;
    }
}

bool FireTeams::isLeader(const CombatScratch& scratch, std::size_t soldier) const
{
    return scratch.teamRank[soldier] == 0;
}

void FireTeams::assignTeams(CrowdData& crowd, const std::vector<int>& roster)
{
    // 조가 없는 병사(새로 들어온 병사)는 빈자리가 있는 가장 앞 조에 넣는다.
    counts.assign(1, 0);
    for (const int j : roster)
    {
        const std::uint8_t team = crowd.agent.team[static_cast<std::size_t>(j)];
        if (team == NO_TEAM)
        {
            continue;
        }
        if (team >= counts.size())
        {
            counts.resize(static_cast<std::size_t>(team) + 1, 0);
        }
        ++counts[team];
    }
    for (const int j : roster)
    {
        std::uint8_t& team = crowd.agent.team[static_cast<std::size_t>(j)];
        if (team != NO_TEAM)
        {
            continue;
        }
        std::size_t pick = 0;
        while (pick < counts.size() && counts[pick] >= TEAM_SIZE)
        {
            ++pick;
        }
        if (pick == counts.size())
        {
            counts.push_back(0);
        }
        team = static_cast<std::uint8_t>(std::min<std::size_t>(pick, NO_TEAM - 1));
        ++counts[team];
    }
}

void FireTeams::planGroup(const CrowdData& crowd, CombatScratch& scratch, const SquadState& squad, int group)
{
    const std::vector<int>& roster = scratch.roster[static_cast<std::size_t>(group)];
    std::vector<TeamPlan>& plans = scratch.teams[static_cast<std::size_t>(group)];

    // 이전 단계의 바라보는 방향을 이어 받아, 멈춰 있을 때 방향이 튀지 않게 한다.
    float facing = 0.0f;
    if (!plans.empty())
    {
        facing = plans[0].facing;
    }
    members.assign(counts.size(), std::vector<int>());
    for (std::vector<int>& list : members)
    {
        list.clear();
    }
    for (const int j : roster)
    {
        members[crowd.agent.team[static_cast<std::size_t>(j)]].push_back(j);
    }

    const float toX = squad.pointX - squad.centerX;
    const float toZ = squad.pointZ - squad.centerZ;
    // 목표 근처에서는 방향을 바꾸지 않는다. 중심이 목표를 지나칠 때 대형이 뒤집혀 맴도는 것을 막는다.
    if (toX * toX + toZ * toZ > TEAM_FACE_DISTANCE * TEAM_FACE_DISTANCE)
    {
        facing = std::atan2(toX, toZ);
    }
    if (squad.op != SQUAD_ADVANCE)
    {
        facing = squad.bearing;
    }
    const float aheadX = std::sin(facing);
    const float aheadZ = std::cos(facing);
    const float rightX = std::cos(facing);
    const float rightZ = -std::sin(facing);

    int active = 0;
    for (const std::vector<int>& list : members)
    {
        if (!list.empty())
        {
            ++active;
        }
    }

    plans.assign(members.size(), TeamPlan{});
    int slot = 0;
    for (std::size_t t = 0; t < members.size(); ++t)
    {
        std::vector<int>& list = members[t];
        if (list.empty())
        {
            continue;
        }
        // 조 안 순번은 uid 순서다. 조장이 죽으면 다음 uid가 조장을 맡는다.
        std::sort(list.begin(), list.end(), [&crowd](int a, int b)
            { return crowd.agent.uid[static_cast<std::size_t>(a)] < crowd.agent.uid[static_cast<std::size_t>(b)]; });
        for (std::size_t r = 0; r < list.size(); ++r)
        {
            scratch.teamRank[static_cast<std::size_t>(list[r])] = static_cast<int>(r);
        }

        const float side = (static_cast<float>(slot) - static_cast<float>(active - 1) * 0.5f) * TEAM_SPACING;
        float back = 0.0f;
        if (slot % 2 == 1)
        {
            back = TEAM_STAGGER;
        }
        TeamPlan& plan = plans[t];
        plan.leader = list[0];
        plan.members = static_cast<int>(list.size());
        plan.goalX = squad.pointX + rightX * side - aheadX * back;
        plan.goalZ = squad.pointZ + rightZ * side - aheadZ * back;
        plan.facing = facing;
        ++slot;
    }
}

float FireTeams::hashUid(std::uint32_t uid, std::uint32_t salt) const
{
    std::uint32_t h = uid * 2654435761u ^ salt * 2246822519u;
    h ^= h >> 15;
    h *= 2246822519u;
    h ^= h >> 13;
    return static_cast<float>(h & 0xFFFFu) / 65535.0f;
}
