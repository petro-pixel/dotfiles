// M3 Expressive «fast spatial» пружина (dampingRatio 0.6, stiffness 800): помітний відскок ~9 %.
// Для дрібних елементів: кнопки, морфінг форми, ширина активного робочого столу.
// Параметри Qt підібрані вимірюванням: k ≈ 73·spring, c ≈ 71·damping.
import QtQuick
SpringAnimation { spring: 11; damping: 0.42; epsilon: 0.05 }
