#pragma once

#include "ai/spatial_grid.hpp"
#include "crowd_data.hpp"
#include "nav_world.hpp"
#include "profiler.hpp"

#include <vector>

constexpr float WAKE_TIME = 5.0f; // 밀린 유닛이 충돌 검사에 깨어 있는 시간(초)

// 유닛끼리, 그리고 전차·헬기처럼 움직이는 큰 물체와 겹치지 않게 한다.
// CrowdMover가 움직인 뒤에 겹친 만큼 밀어낸다. 마지막은 항상 벽이 이긴다.
class BodyCollider
{
public:
    void setBodies(const std::vector<NavObstacle>& list);
    // 이동 전 위치를 기억한다. 실제로 간 거리로 걷는 동작의 속도를 정한다.
    void begin(const CrowdData& crowd);
    void resolve(CrowdData& crowd, const NavWorld& nav, float delta, Profiler& profiler);

    // 큰 물체 안의 점을 바깥으로 옮긴다.
    void pushFromBodies(const NavWorld& nav, float& x, float& z) const;
    // (x, z)에서 (goalX, goalZ)로 가는 길을 큰 물체가 막으면 돌아갈 모서리로 목표를 바꾼다.
    void detour(float x, float z, float& goalX, float& goalZ) const;

    // 좀비가 활성하고 있는지 아닌지 확인만 하는 로직.
    // 이번에 움직였거나 밀린 지 WAKE_TIME이 지나지 않았으면 1을 담는다.
    void foundActive(const CrowdData& crowd, std::vector<std::uint8_t>& active) const;

private:
    void fillGrid(const CrowdData& crowd);
    // 차량 곁의 유닛과, 벽이 새로 생겼을 때의 모든 유닛을 이번에만 활성으로 만든다.
    void wakeByObstacles(const NavWorld& nav);
    // active 표시를 번호 순서의 목록으로 옮긴다. 이 뒤로는 전체 유닛을 훑지 않는다.
    void listActive();
    // 차량에 닿을 수 있는 유닛을 표시한다. 나머지는 차량과 비교하지 않는다.
    void markNearBodies(std::size_t count);
    void findPairs(const CrowdData& crowd);
    void separate(CrowdData& crowd);
    void touch(CrowdData& crowd, std::size_t unit);
    // 유닛 하나를 차량과 벽 밖으로 민다.
    void pushFromWalls(CrowdData& crowd, const NavWorld& nav, std::size_t unit) const;
    float mobility(const CrowdData& crowd, std::size_t unit) const;
    bool detourAround(const NavObstacle& body, float x, float z, float& goalX, float& goalZ) const;
    // 원점 중심 상자(지역 좌표)를 선분이 지나가는지 본다.
    bool crosses(float halfX, float halfZ, float ax, float az, float bx, float bz) const;

    std::vector<NavObstacle> bodies;
    std::vector<float> startX;
    std::vector<float> startZ;
    std::vector<std::uint8_t> everyone;
    std::vector<int> nearby;
    std::vector<std::uint8_t> active;  // 이번 이동에서 자리가 바뀐 유닛
    std::vector<int> activeUnits;      // active가 1인 유닛의 번호
    std::vector<std::uint8_t> touched; // 이번 풀기에서 이웃에게 밀린 유닛
    std::vector<int> touchedUnits;     // touched가 1인 유닛의 번호
    std::vector<std::uint8_t> nearBody; // 차량에 닿을 수 있는 유닛
    std::vector<int> pairs; // 가까운 두 유닛의 번호가 차례로 들어 있다
    int knownObstacles = 0; // 지난번에 본 장애물 수
    SpatialGrid grid;
};
