#pragma once

#include "ruin_data.hpp"

#include <vector>

// 건물 겉모습(삼각형)만 보고 층과 칸을 짐작해 기둥, 보, 슬래브, 벽체, 지붕을 세운다.
class RuinFramer
{
public:
    // points는 삼각형마다 꼭짓점 셋이다.
    RuinFrame plan(const std::vector<godot::Vector3>& points) const;

private:
    // 땅 가까이에서 바깥벽이 서 있는 면. 처마와 현관 지붕은 무시한다.
    float findWall(const std::vector<godot::Vector3>& points, float height, int axis, float sign) const;
    // (x, z)에서 위로 쏜 선이 만나는 가장 높은 면. 없으면 0
    float roofAt(const std::vector<godot::Vector3>& points, float x, float z) const;
    void measureBays(RuinFrame& frame, const std::vector<godot::Vector3>& points) const;
    void addColumns(RuinFrame& frame, const std::vector<godot::Vector3>& points) const;
    void addBeams(RuinFrame& frame, const std::vector<godot::Vector3>& points) const;
    void addPlates(RuinFrame& frame) const;
    void addWall(RuinFrame& frame, int bayX, int bayZ, int storey, int side) const;
    void addPieces(RuinFrame& frame, int element, int countX, int countY, int countZ) const;
    int storeysAt(const RuinFrame& frame, int bayX, int bayZ) const;
    int nodeAt(const RuinFrame& frame, int x, int z, int storey) const;
    godot::Vector3 nodePlace(const RuinFrame& frame, int x, int z) const;
};
