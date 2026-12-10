import QtQuick
import QtQuick.Shapes
import ".."

// A rounded ring filled with a 45 degree gradient, like Hyprland draws a window border.
Shape {
    id: root

    property var colours: Theme.hyprBorder.active
    property real radius: 0
    readonly property real thickness: Theme.hyprBorder.width

    function loop(l: real, t: real, r: real, b: real, rad: real): string {
        return `M ${l + rad} ${t} H ${r - rad} A ${rad} ${rad} 0 0 1 ${r} ${t + rad} V ${b - rad} A ${rad} ${rad} 0 0 1 ${r - rad} ${b} H ${l + rad} A ${rad} ${rad} 0 0 1 ${l} ${b - rad} V ${t + rad} A ${rad} ${rad} 0 0 1 ${l + rad} ${t} Z`;
    }

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillRule: ShapePath.OddEvenFill
        strokeColor: "transparent"

        fillGradient: LinearGradient {
            x1: 0
            y1: 0
            x2: root.width
            y2: root.height

            GradientStop {
                position: Theme.hyprBorder.stops[0]
                color: root.colours[0]
            }

            GradientStop {
                position: Theme.hyprBorder.stops[1]
                color: root.colours[1]
            }

            GradientStop {
                position: Theme.hyprBorder.stops[2]
                color: root.colours[2]
            }

            GradientStop {
                position: Theme.hyprBorder.stops[3]
                color: root.colours[3]
            }
        }

        PathSvg {
            path: root.loop(0, 0, root.width, root.height, Math.max(1, root.radius))
        }

        PathSvg {
            path: root.loop(root.thickness, root.thickness, root.width - root.thickness, root.height - root.thickness, Math.max(1, root.radius - root.thickness))
        }
    }
}
