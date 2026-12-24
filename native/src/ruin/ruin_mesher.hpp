#pragma once

#include "ruin_data.hpp"

#include <vector>

// 원본 건물의 겉면을 뼈대의 칸과 층을 따라 잘라 벽체와 지붕 덩어리에 붙이고,
// 부서졌을 때 드러날 콘크리트 속살(기둥, 보, 슬래브, 벽 두께)을 만든다.
class RuinMesher
{
public:
    // corners는 꼭짓점마다 위치 3, 법선 3, UV 2다.
    void addSkin(RuinModel& model, const std::vector<float>& corners) const;
    // 겉면을 다 붙인 뒤 벽과 지붕 덩어리의 크기를 맞추고 속살과 무게를 만든다.
    void finish(RuinModel& model) const;

private:
    // 평면 axis = value로 다각형들을 자른다.
    void cut(std::vector<std::vector<float>>& polygons, int axis, float value) const;
    int findPiece(const RuinFrame& frame, const godot::Vector3& point, const godot::Vector3& normal) const;
    int pieceAt(const RuinFrame& frame, int element, const godot::Vector3& point) const;
    void addBox(RuinSurface& surface, const godot::Vector3& center, const godot::Vector3& half, int piece) const;
    float jitter(int seed) const;
};
