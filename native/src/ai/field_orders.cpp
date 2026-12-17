#include "field_orders.hpp"
#include "combat_tuning.hpp"

#include <algorithm>

void FieldOrders::give(SquadState& squad, std::uint8_t order, float x, float z, float radius)
{
    squad.briefed = true;
    squad.order = order;
    squad.objX = x;
    squad.objZ = z;
    squad.radius = radius;
    squad.sweep = 0;
    squad.quiet = 0.0f;
    squad.goalX = x;
    squad.goalZ = z;
    setPhase(squad, PHASE_ADVANCE);
}

void FieldOrders::update(SquadState& squad, const SquadPicture& picture)
{
    switch (squad.phase)
    {
    case PHASE_ADVANCE:
        squad.goalX = squad.objX;
        squad.goalZ = squad.objZ;
        if (isNear(picture, squad.objX, squad.objZ, std::max(ARRIVE_RADIUS, squad.radius * SWEEP_SHARE)))
        {
            if (squad.order == ORDER_SECURE)
            {
                setPhase(squad, PHASE_TAKE);
            }
            else
            {
                setPhase(squad, PHASE_DONE);
            }
        }
        break;
    case PHASE_TAKE:
        squad.goalX = squad.objX;
        squad.goalZ = squad.objZ;
        if (squad.quiet >= TAKE_QUIET)
        {
            squad.sweep = 0;
            setPhase(squad, PHASE_CLEAR);
        }
        break;
    case PHASE_CLEAR:
        if (picture.known > 0)
        {
            setPhase(squad, PHASE_TAKE);
            break;
        }
        sweepPoint(squad, squad.sweep, squad.goalX, squad.goalZ);
        if (isNear(picture, squad.goalX, squad.goalZ, SWEEP_REACHED))
        {
            ++squad.sweep;
            if (squad.sweep >= SWEEP_POINTS)
            {
                setPhase(squad, PHASE_HOLD);
                squad.goalX = squad.objX;
                squad.goalZ = squad.objZ;
            }
        }
        break;
    default:
        squad.goalX = squad.objX;
        squad.goalZ = squad.objZ;
        break;
    }
}

void FieldOrders::setPhase(SquadState& squad, std::uint8_t phase)
{
    squad.phase = phase;
}

void FieldOrders::sweepPoint(const SquadState& squad, int index, float& x, float& z) const
{
    // 목표 지역 안을 사방으로 한 번씩 돈다.
    const float reach = squad.radius * SWEEP_SHARE;
    x = squad.objX;
    z = squad.objZ;
    if (index == 0)
    {
        z -= reach;
    }
    else if (index == 1)
    {
        x += reach;
    }
    else if (index == 2)
    {
        z += reach;
    }
    else
    {
        x -= reach;
    }
}

bool FieldOrders::isNear(const SquadPicture& picture, float x, float z, float radius) const
{
    const float dx = picture.centerX - x;
    const float dz = picture.centerZ - z;
    return dx * dx + dz * dz <= radius * radius;
}
