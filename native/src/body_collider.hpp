#pragma once

#include "ai/spatial_grid.hpp"
#include "crowd_data.hpp"
#include "nav_world.hpp"

#include <vector>

// 유닛끼리, 그리고 전차·헬기처럼 움직이는 큰 물체와 겹치지 않게 한다.
// CrowdMover가 움직인 뒤에 겹친 만큼 밀어낸다. 마지막은 항상 벽이 이긴다.
class BodyCollider
{
public:
    void setBodies(const std::vector<NavObstacle>& list);
    // 이동 전 위치를 기억한다. 실제로 간 거리로 걷는 동작의 속도를 정한다.
    void begin(const CrowdData& crowd);
    void resolve(CrowdData& crowd, const NavWorld& nav, float delta);

    // 큰 물체 안의 점을 바깥으로 옮긴다.
    void pushFromBodies(const NavWorld& nav, float& x, float& z) const;
    // (x, z)에서 (goalX, goalZ)로 가는 길을 큰 물체가 막으면 돌아갈 모서리로 목표를 바꾼다.
    void detour(float x, float z, float& goalX, float& goalZ) const;

private:
    void findPairs(const CrowdData& crowd);
    void separate(CrowdData& crowd);
    float mobility(const CrowdData& crowd, std::size_t unit) const;
    bool detourAround(const NavObstacle& body, float x, float z, float& goalX, float& goalZ) const;
    // 원점 중심 상자(지역 좌표)를 선분이 지나가는지 본다.
    bool crosses(float halfX, float halfZ, float ax, float az, float bx, float bz) const;

    std::vector<NavObstacle> bodies;
    std::vector<float> startX;
    std::vector<float> startZ;
    std::vector<std::uint8_t> everyone;
    std::vector<int> nearby;
    std::vector<std::uint8_t> touched; // 이번 풀기에서 이웃에게 밀린 유닛
    std::vector<int> pairs; // 가까운 두 유닛의 번호가 차례로 들어 있다
    SpatialGrid grid;
};
