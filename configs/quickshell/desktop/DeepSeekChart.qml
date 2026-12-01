import QtQuick
import QtQuick.Layouts
import ".."

// The balance over the last week as a stepped, filled line like the bar's traffic chart; the newest reading is at the right edge.
ColumnLayout {
    id: root

    spacing: Theme.spacing.extraSmall

    Connections {
        function onSeriesChanged(): void {
            canvas.requestPaint();
        }

        target: DeepSeek
    }

    Connections {
        function onAccentTextChanged(): void {
            canvas.requestPaint();
        }

        target: Theme
    }

    Canvas {
        id: canvas

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const data = DeepSeek.series;
            if (data.length < 2)
                return;
            const to = DeepSeek.stamp / 1000;
            const from = to - Theme.deepseek.days * 86400;
            const lo = data.reduce((m, s) => Math.min(m, s.v), Infinity);
            const hi = data.reduce((m, s) => Math.max(m, s.v), -Infinity);
            const room = height - Theme.bar.chartLine;
            const x = t => Math.max(0, Math.min(width, (t - from) / (to - from) * width));
            // A flat balance sits in the middle.
            const y = v => height - Theme.bar.chartLine / 2 - (hi > lo ? (v - lo) / (hi - lo) : 0.5) * room;
            ctx.lineWidth = Theme.bar.chartLine;
            ctx.lineJoin = "round";
            // The balance stays what it was until the next reading.
            ctx.beginPath();
            ctx.moveTo(x(data[0].t), y(data[0].v));
            for (let i = 1; i < data.length; i++) {
                ctx.lineTo(x(data[i].t), y(data[i - 1].v));
                ctx.lineTo(x(data[i].t), y(data[i].v));
            }
            ctx.lineTo(width, y(data[data.length - 1].v));
            ctx.strokeStyle = Theme.accentText;
            ctx.stroke();
            ctx.lineTo(width, height);
            ctx.lineTo(x(data[0].t), height);
            ctx.closePath();
            ctx.fillStyle = Qt.alpha(Theme.accentText, Theme.bar.chartFill);
            ctx.fill();
        }
        // Not painted while hidden, so the fade-in paints once it shows.
        onVisibleChanged: if (visible)
            requestPaint()
        onWidthChanged: requestPaint()

        Layout.fillWidth: true
        Layout.preferredHeight: Theme.deepseek.chartHeight
    }

    RowLayout {
        Layout.fillWidth: true

        Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: I18n.t("Last %1 days").arg(Theme.deepseek.days)
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.smaller
        }

        Text {
            textFormat: Text.PlainText
            text: I18n.t("Used today %1").arg(DeepSeek.symbol + DeepSeek.usedToday.toFixed(2))
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.smaller

            font.features: ({
                    tnum: 1
                })
        }
    }
}
