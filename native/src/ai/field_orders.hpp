#pragma once

#include "tactics_data.hpp"

// 플레이어 명령의 진행. 이동 명령은 도착하면 끝난다.
// 확보 명령은 진출 → 장악 → 소탕 → 확보 순서로 간다. 소탕 중 좀비를 만나면 다시 장악으로 돌아간다.
class FieldOrders
{
public:
    void give(SquadState& squad, std::uint8_t order, float x, float z, float radius);
    // 분대가 지금 가야 할 지점(squad.goalX, goalZ)을 정한다. squad.quiet은 SquadTactics가 센다.
    void update(SquadState& squad, const SquadPicture& picture);

private:
    void setPhase(SquadState& squad, std::uint8_t phase);
    void sweepPoint(const SquadState& squad, int index, float& x, float& z) const;
    bool isNear(const SquadPicture& picture, float x, float z, float radius) const;
};
