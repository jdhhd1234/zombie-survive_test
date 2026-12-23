#pragma once

// 작전 지역 전체를 덮는 사각형(미터). 길찾기와 시야 격자가 이 값으로 크기를 정하고,
// GDScript는 CrowdSystem.MAP_* 상수로 읽는다. 크기는 8의 배수여야 한다(시야와 엄폐 격자 한 칸).
constexpr int MAP_ORIGIN_X = -160;
constexpr int MAP_ORIGIN_Z = -520;
constexpr int MAP_SIZE_X = 2160;
constexpr int MAP_SIZE_Z = 1040;
