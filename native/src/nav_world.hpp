#pragma once

#include "nav_data.hpp"

#include <vector>

// 건물과 소품의 충돌, 길찾기, 엄폐 지점.
// 장애물은 격자 칸에 미리 그려 두고, 유닛은 칸 단위로 길을 찾은 뒤 실제 모양으로 밀려난다.
class NavWorld
{
public:
    void clear();
    // size는 회전 전 X, Z 길이(m), yaw는 라디안이다. cover면 가장자리에 엄폐 지점을 만든다.
    // 돌려주는 번호로 removeObstacle을 부를 수 있다.
    int addObstacle(float x, float z, float sizeX, float sizeZ, float yaw, bool cover, float height);
    // 무너진 건물을 치운다. 그 자리로 다시 다닐 수 있다.
    void removeObstacle(int index);
    // (x, z) 둘레에서 가장 높은 장애물의 높이. 없으면 0
    float heightAt(float x, float z) const;
    // 가로등처럼 가는 원기둥. 몸은 막지만 길찾기 칸은 막지 않는다.
    void addPost(float x, float z, float width);
    NavObstacle makeBox(float x, float z, float sizeX, float sizeZ, float yaw) const;
    int getObstacleCount() const;

    bool isBlocked(float x, float z) const;
    // 길찾기 칸 번호. 지역 밖이면 -1
    int cellOf(float x, float z) const;
    bool isCellBlocked(int cell) const;
    // 막힌 칸이 바뀔 때마다 늘어난다. 미리 계산한 길을 버릴 때를 알려 준다.
    std::uint32_t getRevision() const;
    // 두 점 사이에 막힌 칸이 없는지. 두 끝점이 있는 칸은 보지 않는다.
    bool lineClear(float ax, float az, float bx, float bz) const;
    // 거쳐 갈 점을 out에 x, z 순서로 담는다. 마지막은 goal이다. 길이 없으면 false
    bool findPath(float sx, float sz, float gx, float gz, std::vector<float>& out);
    // 지금까지 findPath가 뒤진 칸 수. 한 단계에 쓰는 시간을 제한할 때 차이를 본다.
    std::uint64_t getSearched() const;
    // 원이 장애물과 겹치면 밖으로 민다.
    void pushOut(float& x, float& z, float radius) const;
    // 원이 이 상자와 겹치면 밖으로 밀고 true를 돌려준다.
    bool pushFromBox(const NavObstacle& box, float& x, float& z, float radius) const;

    const std::vector<CoverPoint>& getCover() const;
    // (x, z)에서 radius 안의 엄폐 지점 번호
    void coverNear(float x, float z, float radius, std::vector<int>& out) const;

private:
    bool inside(const NavObstacle& box, float x, float z, float inflate) const;
    void rasterize(int index);
    // 장애물이 걸치는 칸 번호를 out에 담는다.
    void coveredCells(const NavObstacle& box, std::vector<int>& out) const;
    void addCoverEdges(const NavObstacle& box);
    void addCoverPoint(float x, float z, float normalX, float normalZ);
    void hideCoveredPoints(const NavObstacle& box);
    void smooth(float sx, float sz, float gx, float gz, std::vector<float>& out) const;
    float heuristic(int a, int b) const;
    bool reuseRoute(float sx, float sz, float gx, float gz, std::vector<float>& out) const;
    void rememberRoute(float sx, float sz, float gx, float gz, const std::vector<float>& points);

    std::vector<NavObstacle> obstacles;
    std::vector<std::uint8_t> blocked = std::vector<std::uint8_t>(NAV_WIDTH * NAV_HEIGHT, 0);
    std::vector<std::vector<int>> cellObstacles = std::vector<std::vector<int>>(NAV_WIDTH * NAV_HEIGHT);
    std::vector<CoverPoint> cover;
    std::vector<std::vector<int>> coverBuckets;
    NavSearch search;
    std::uint64_t searched = 0;
    std::uint32_t revision = 0;
    std::vector<NavRoute> routes;
    std::size_t nextRoute = 0;
};
