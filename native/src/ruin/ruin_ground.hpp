#pragma once

#include "ruin_data.hpp"

#include <vector>

// 부서진 건물의 1층에서 길을 막는 것(남은 벽, 기둥, 높이 쌓인 잔해)을 상자로 모은다.
class RuinGround
{
public:
    // 상자마다 세계 좌표의 x, z, 폭 x, 폭 z, 회전, 높이
    std::vector<float> findBoxes(const RuinModel& model, const RuinSite& site) const;

private:
    void addBox(const RuinSite& site, const godot::Vector3& center, const godot::Vector3& half,
        std::vector<float>& boxes) const;
};
