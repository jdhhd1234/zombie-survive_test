#pragma once

// 맵 생성기가 땅을 칠하고 건물을 놓는 넓이(미터). 유닛이 다니는 map_area.hpp보다 넓어서
// 작전 지역 밖으로도 도시가 이어져 보인다. tools/survey_city.py의 CANVAS와 같아야 한다.
constexpr int CANVAS_ORIGIN_X = -960;
constexpr int CANVAS_ORIGIN_Z = -1240;
constexpr int CANVAS_SIZE_X = 3760;
constexpr int CANVAS_SIZE_Z = 2480;
