#include "squad_tactics.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void SquadTactics::setEnabled(bool value)
{
    enabled = value;
}

void SquadTactics::brief(CrowdData& crowd, std::vector<SquadState>& squads, int group, std::uint8_t order, float x,
    float z, float radius)
{
    SquadState& squad = squads[static_cast<std::size_t>(group)];
    orders.give(squad, order, x, z, radius);
    // 플레이어 명령이 분대의 작전보다 먼저다. 접촉이 남아 있으면 다음 판단에서 다시 멈춘다.
    squad.thinkTimer = 0.0f;
    squad.orderAge = 0.0f;
    squad.flanked = false;
    squad.op = SQUAD_ADVANCE;
    squad.opTime = 0.0f;
    squad.scale = 1.0f;
    squad.pointX = x;
    squad.pointZ = z;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (crowd.group[i] == group && crowd.kind[i] != UNIT_KIND_ZOMBIE)
        {
            crowd.agent.role[i] = ROLE_FOLLOW;
        }
    }
}

void SquadTactics::update(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch,
    std::vector<SquadState>& squads, float delta)
{
    for (std::size_t g = 0; g < squads.size(); ++g)
    {
        if (scratch.roster[g].empty())
        {
            continue;
        }
        const int group = static_cast<int>(g);
        SquadState& squad = squads[g];
        squad.recentLosses -= squad.recentLosses * std::min(1.0f, delta / LOSS_MEMORY);
        squad.opTime += delta;
        squad.thinkTimer -= delta;
        if (squad.thinkTimer > 0.0f)
        {
            continue;
        }
        squad.thinkTimer = SQUAD_THINK;

        SquadPicture picture;
        survey(crowd, scratch, squad, group, picture);
        squad.centerX = picture.centerX;
        squad.centerZ = picture.centerZ;
        if (picture.known > 0)
        {
            squad.quiet = 0.0f;
        }
        else
        {
            squad.quiet += SQUAD_THINK;
        }

        if (squad.briefed)
        {
            orders.update(squad, picture);
        }
        else
        {
            squad.goalX = groups.targetX[g];
            squad.goalZ = groups.targetZ[g];
        }

        if (!enabled)
        {
            squad.pointX = squad.goalX;
            squad.pointZ = squad.goalZ;
            continue;
        }
        decide(crowd, groups, scratch, squad, group, picture);
        pickFocus(squad, picture);
    }
}

void SquadTactics::slotOf(const CrowdData& crowd, const SquadState& squad, std::size_t soldier, float& x,
    float& z) const
{
    const float rightX = std::cos(squad.bearing);
    const float rightZ = -std::sin(squad.bearing);
    const float aheadX = std::sin(squad.bearing);
    const float aheadZ = std::cos(squad.bearing);
    const std::uint8_t role = crowd.agent.role[soldier];

    if (role == ROLE_MANOEUVRE)
    {
        // 횡대 끝에서 앞쪽으로 45도 꺾여 늘어선다. 몰려오는 좀비를 비스듬히 쏜다.
        const float dirX = (rightX * squad.flankSide + aheadX) * 0.7071f;
        const float dirZ = (rightZ * squad.flankSide + aheadZ) * 0.7071f;
        const float along = static_cast<float>(crowd.agent.rank[soldier]) * FLANK_SPACING;
        x = squad.flankX + dirX * along;
        z = squad.flankZ + dirZ * along;
        return;
    }
    if (role == ROLE_BASE_OF_FIRE)
    {
        // 내 대열 자리를 위협 방향 기준으로 나눠, 옆으로는 벌리고 앞뒤로는 좁힌다.
        const float side = (crowd.offsetX[soldier] * rightX + crowd.offsetZ[soldier] * rightZ) * squad.scale;
        const float ahead = (crowd.offsetX[soldier] * aheadX + crowd.offsetZ[soldier] * aheadZ) * squad.depth;
        x = squad.baseX + rightX * side + aheadX * ahead;
        z = squad.baseZ + rightZ * side + aheadZ * ahead;
        return;
    }
    x = squad.pointX + crowd.offsetX[soldier] * squad.scale;
    z = squad.pointZ + crowd.offsetZ[soldier] * squad.scale;
}

void SquadTactics::survey(const CrowdData& crowd, const CombatScratch& scratch, const SquadState& squad,
    int group, SquadPicture& picture) const
{
    const AgentData& agent = crowd.agent;
    const std::vector<int>& roster = scratch.roster[static_cast<std::size_t>(group)];
    double sumX = 0.0;
    double sumZ = 0.0;
    for (const int j : roster)
    {
        const std::size_t i = static_cast<std::size_t>(j);
        sumX += crowd.x[i];
        sumZ += crowd.z[i];
        ++picture.members;
        if (agent.broken[i] != 0)
        {
            ++picture.broken;
        }
        else if (agent.hp[i] <= WOUNDED_HP)
        {
            ++picture.wounded;
        }
        else
        {
            ++picture.fighters;
        }
    }
    picture.centerX = static_cast<float>(sumX / std::max(1, picture.members));
    picture.centerZ = static_cast<float>(sumZ / std::max(1, picture.members));

    // 분대가 아는 것은 보고된 접촉뿐이다. 지금 위치가 아니라 보고된 위치를 쓴다.
    const float sightSq = SQUAD_SIGHT * SQUAD_SIGHT;
    double threatX = 0.0;
    double threatZ = 0.0;
    float nearestSq = sightSq;
    for (const SquadContact& contact : squad.contacts)
    {
        const float dx = contact.x - picture.centerX;
        const float dz = contact.z - picture.centerZ;
        const float distanceSq = dx * dx + dz * dz;
        if (distanceSq > sightSq)
        {
            continue;
        }
        threatX += contact.x;
        threatZ += contact.z;
        nearestSq = std::min(nearestSq, distanceSq);
        ++picture.known;
    }
    picture.bearing = squad.bearing;
    picture.nearest = std::sqrt(nearestSq);
    if (picture.known == 0)
    {
        return;
    }
    picture.threatX = static_cast<float>(threatX / picture.known);
    picture.threatZ = static_cast<float>(threatZ / picture.known);
    picture.bearing = std::atan2(picture.threatX - picture.centerX, picture.threatZ - picture.centerZ);

    const float rightX = std::cos(picture.bearing);
    const float rightZ = -std::sin(picture.bearing);
    const float aheadX = std::sin(picture.bearing);
    const float aheadZ = std::cos(picture.bearing);
    for (const SquadContact& contact : squad.contacts)
    {
        const float dx = contact.x - picture.centerX;
        const float dz = contact.z - picture.centerZ;
        if (dx * dx + dz * dz <= sightSq)
        {
            picture.lateral += dx * rightX + dz * rightZ;
        }
    }
    bool first = true;
    for (const int j : roster)
    {
        const std::size_t i = static_cast<std::size_t>(j);
        const float ahead = (crowd.x[i] - picture.centerX) * aheadX + (crowd.z[i] - picture.centerZ) * aheadZ;
        const float slot = crowd.offsetX[i] * aheadX + crowd.offsetZ[i] * aheadZ;
        if (first || ahead > picture.front)
        {
            picture.front = ahead;
        }
        if (first || slot > picture.frontSlot)
        {
            picture.frontSlot = slot;
        }
        first = false;
    }
}

void SquadTactics::decide(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch,
    SquadState& squad, int group, const SquadPicture& picture)
{
    if (picture.members == 0)
    {
        return;
    }
    const float fighters = static_cast<float>(std::max(1, picture.fighters));
    const float ratio = static_cast<float>(picture.known) / fighters;
    const float members = static_cast<float>(picture.members);
    const float lossShare = squad.recentLosses / (members + squad.recentLosses);
    const float brokenShare = static_cast<float>(picture.broken) / members;
    const float spacing = std::max(0.1f, groups.spacing[static_cast<std::size_t>(group)]);

    squad.scale = 1.0f;
    if (picture.known > 0)
    {
        squad.scale = std::max(1.0f, DEPLOY_SPACING / spacing);
    }

    const bool shaken = brokenShare >= RECOVER_BROKEN || lossShare >= RECOVER_LOSS;
    if (squad.op != SQUAD_RECOVER && shaken && picture.known > 0)
    {
        // 무너지기 시작하면 위협 반대쪽으로 물러나 다시 모인다.
        setOp(crowd, scratch, squad, group, SQUAD_RECOVER, ROLE_FOLLOW);
        squad.pointX = picture.centerX - std::sin(picture.bearing) * RECOVER_DISTANCE;
        squad.pointZ = picture.centerZ - std::cos(picture.bearing) * RECOVER_DISTANCE;
        return;
    }

    switch (squad.op)
    {
    case SQUAD_RECOVER:
        if (squad.opTime >= RECOVER_MIN_TIME && brokenShare <= RECOVER_RALLY
            && (picture.known == 0 || picture.nearest > RECOVER_CLEAR))
        {
            if (picture.known > 0)
            {
                deployLine(crowd, groups, scratch, squad, group, picture);
            }
            else
            {
                setOp(crowd, scratch, squad, group, SQUAD_ADVANCE, ROLE_FOLLOW);
            }
        }
        break;
    case SQUAD_ADVANCE:
        if (picture.known > 0 && picture.nearest <= ENGAGE_RANGE)
        {
            deployLine(crowd, groups, scratch, squad, group, picture);
        }
        break;
    case SQUAD_FIX:
        if (picture.known == 0)
        {
            if (squad.quiet >= FIX_LOST_TIME)
            {
                squad.flanked = false;
                setOp(crowd, scratch, squad, group, SQUAD_ADVANCE, ROLE_FOLLOW);
            }
        }
        else if (squad.opTime >= FIX_SETTLE && ratio < ASSAULT_RATIO && picture.nearest > ASSAULT_MIN_DISTANCE)
        {
            setOp(crowd, scratch, squad, group, SQUAD_ASSAULT, ROLE_FOLLOW);
        }
        else if (squad.opTime >= FIX_SETTLE && !squad.flanked && picture.fighters >= FLANK_MIN_FIGHTERS
            && ratio >= FLANK_RATIO && picture.nearest >= FLANK_SAFE)
        {
            planFlank(crowd, scratch, squad, group, picture);
        }
        else if (squad.opTime >= FIX_SETTLE && !squad.flanked
            && angleGap(picture.bearing, squad.bearing) > 1.05f)
        {
            // 위협이 다른 쪽에서 오면 그쪽으로 다시 벌려 선다.
            deployLine(crowd, groups, scratch, squad, group, picture);
        }
        break;
    case SQUAD_FLANK:
        if (squad.opTime >= FLANK_TIMEOUT || picture.nearest < ASSAULT_MIN_DISTANCE
            || (squad.opTime >= FLANK_HOLD && flankArrived(crowd, scratch, squad, group)))
        {
            // 자리를 그대로 두고 다시 견제로 판단한다.
            squad.flanked = true;
            squad.op = SQUAD_FIX;
            squad.opTime = 0.0f;
        }
        break;
    default:
        if (picture.known == 0)
        {
            if (squad.quiet >= FIX_LOST_TIME)
            {
                setOp(crowd, scratch, squad, group, SQUAD_ADVANCE, ROLE_FOLLOW);
            }
        }
        else if (ratio >= ASSAULT_STOP_RATIO)
        {
            deployLine(crowd, groups, scratch, squad, group, picture);
        }
        break;
    }

    if (squad.op == SQUAD_ADVANCE)
    {
        squad.pointX = squad.goalX;
        squad.pointZ = squad.goalZ;
    }
    else if (squad.op == SQUAD_ASSAULT && picture.known > 0)
    {
        squad.pointX = picture.threatX;
        squad.pointZ = picture.threatZ;
    }
}

void SquadTactics::setOp(CrowdData& crowd, const CombatScratch& scratch, SquadState& squad, int group,
    std::uint8_t op, std::uint8_t role)
{
    squad.op = op;
    squad.opTime = 0.0f;
    for (const int j : scratch.roster[static_cast<std::size_t>(group)])
    {
        crowd.agent.role[static_cast<std::size_t>(j)] = role;
    }
}

void SquadTactics::deployLine(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch,
    SquadState& squad, int group, const SquadPicture& picture)
{
    // 앞줄은 그 자리에 서고, 뒷줄은 앞으로 다가와 옆으로 벌려 선다. 그래야 모두가 사거리 안에서 쏜다.
    const float spacing = std::max(0.1f, groups.spacing[static_cast<std::size_t>(group)]);
    squad.depth = std::min(1.0f, DEPTH_GAP / spacing);
    squad.bearing = picture.bearing;
    const float shift = picture.front - picture.frontSlot * squad.depth;
    squad.baseX = picture.centerX + std::sin(picture.bearing) * shift;
    squad.baseZ = picture.centerZ + std::cos(picture.bearing) * shift;
    setOp(crowd, scratch, squad, group, SQUAD_FIX, ROLE_BASE_OF_FIRE);
}

void SquadTactics::planFlank(CrowdData& crowd, const CombatScratch& scratch, SquadState& squad, int group,
    const SquadPicture& picture)
{
    // 좀비가 덜 몰린 쪽으로 돈다.
    squad.flankSide = 1.0f;
    if (picture.lateral > 0.0f)
    {
        squad.flankSide = -1.0f;
    }
    const float rightX = std::cos(squad.bearing);
    const float rightZ = -std::sin(squad.bearing);

    // 그쪽 끝에 선 싸울 수 있는 병사부터 기동조가 된다.
    candidates.clear();
    float edge = 0.0f;
    for (const int j : scratch.roster[static_cast<std::size_t>(group)])
    {
        const std::size_t i = static_cast<std::size_t>(j);
        const float side = (crowd.offsetX[i] * rightX + crowd.offsetZ[i] * rightZ) * squad.scale;
        edge = std::max(edge, side * squad.flankSide);
        if (crowd.agent.broken[i] == 0 && crowd.agent.hp[i] > WOUNDED_HP)
        {
            candidates.emplace_back(-side * squad.flankSide, j);
        }
    }
    std::sort(candidates.begin(), candidates.end());
    const std::size_t team = static_cast<std::size_t>(
        std::ceil(static_cast<float>(picture.fighters) * FLANK_SHARE));
    for (std::size_t k = 0; k < candidates.size() && k < team; ++k)
    {
        const std::size_t i = static_cast<std::size_t>(candidates[k].second);
        crowd.agent.role[i] = ROLE_MANOEUVRE;
        crowd.agent.rank[i] = static_cast<int>(k);
    }
    squad.flankX = squad.baseX + rightX * squad.flankSide * (edge + FLANK_GAP);
    squad.flankZ = squad.baseZ + rightZ * squad.flankSide * (edge + FLANK_GAP);
    squad.op = SQUAD_FLANK;
    squad.opTime = 0.0f;
}

bool SquadTactics::flankArrived(const CrowdData& crowd, const CombatScratch& scratch, const SquadState& squad,
    int group) const
{
    const float reachedSq = (SLOT_REACHED * 3.0f) * (SLOT_REACHED * 3.0f);
    for (const int j : scratch.roster[static_cast<std::size_t>(group)])
    {
        const std::size_t i = static_cast<std::size_t>(j);
        if (crowd.agent.role[i] != ROLE_MANOEUVRE || crowd.agent.broken[i] != 0)
        {
            continue;
        }
        float x = 0.0f;
        float z = 0.0f;
        slotOf(crowd, squad, i, x, z);
        const float dx = x - crowd.x[i];
        const float dz = z - crowd.z[i];
        if (dx * dx + dz * dz > reachedSq)
        {
            return false;
        }
    }
    return true;
}

void SquadTactics::pickFocus(SquadState& squad, const SquadPicture& picture) const
{
    // 분대 중심에 가장 가까운 좀비에 화력을 모은다.
    squad.focusUid = NO_UID;
    float bestSq = SQUAD_SIGHT * SQUAD_SIGHT;
    for (const SquadContact& contact : squad.contacts)
    {
        const float dx = contact.x - picture.centerX;
        const float dz = contact.z - picture.centerZ;
        if (dx * dx + dz * dz < bestSq)
        {
            bestSq = dx * dx + dz * dz;
            squad.focusUid = contact.uid;
        }
    }
}

float SquadTactics::angleGap(float a, float b) const
{
    const float pi = 3.14159265f;
    float gap = std::fabs(a - b);
    while (gap > pi)
    {
        gap = std::fabs(gap - 2.0f * pi);
    }
    return gap;
}
