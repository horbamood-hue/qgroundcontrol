import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

/// On-screen buttons which change the altitude of a flying multirotor by a fixed step.
Rectangle {
    id:         _root
    width:      buttonColumn.width + _margin * 2
    height:     buttonColumn.height + _margin * 2
    radius:     ScreenTools.defaultBorderRadius
    color:      qgcPal.window
    visible:    guidedController && guidedController.showChangeAlt && _activeVehicle && _activeVehicle.multiRotor

    property var guidedController

    property var    _activeVehicle:     QGroundControl.multiVehicleManager.activeVehicle
    property var    _flyViewSettings:   QGroundControl.settingsManager.flyViewSettings
    property var    _units:             QGroundControl.unitsConversion
    property real   _margin:            ScreenTools.defaultFontPixelWidth / 2
    property string _flightMode:        _activeVehicle ? _activeVehicle.flightMode : ""
    property bool   _confirmVisible:    guidedController ? guidedController.guidedUIVisible : false

    // Target of the last button press (meters, relative to home). NaN when there is none.
    // Quick repeated presses add up: +10 +10 means 20 meters, even if the vehicle has barely moved yet.
    property real   _targetAlt:         NaN

    function _clearTarget() {
        _targetAlt = NaN
        targetTimeout.stop()
    }

    function _changeAltitude(stepMeters) {
        var currentAlt = _activeVehicle.altitudeRelative.rawValue
        if (isNaN(currentAlt)) {
            return
        }
        var minAlt = _units.appSettingsVerticalDistanceUnitsToMeters(_flyViewSettings.guidedMinimumAltitude.value)
        var maxAlt = _units.appSettingsVerticalDistanceUnitsToMeters(_flyViewSettings.guidedMaximumAltitude.value)
        var baseAlt = isNaN(_targetAlt) ? currentAlt : _targetAlt
        var newAlt = baseAlt + stepMeters

        // Respect the limits, but never move opposite to the pressed button
        if (stepMeters > 0) {
            newAlt = Math.min(newAlt, Math.max(maxAlt, baseAlt))
        } else {
            newAlt = Math.max(newAlt, Math.min(minAlt, baseAlt))
        }
        if (Math.abs(newAlt - baseAlt) < 0.01) {
            return
        }

        if (isNaN(_targetAlt)) {
            modeChangeGrace.restart()
        }
        _targetAlt = newAlt
        targetTimeout.restart()
        _activeVehicle.guidedModeChangeAltitude(newAlt - currentAlt, false /* pauseVehicle */)
    }

    // A remembered target must not survive anything else which may redirect the vehicle
    on_ActiveVehicleChanged:    _clearTarget()
    on_ConfirmVisibleChanged:   _clearTarget()
    onVisibleChanged:           _clearTarget()
    on_FlightModeChanged: {
        // The first press may itself switch to Guided/Hold mode, so allow for that
        if (targetTimeout.running && modeChangeGrace.running) {
            return
        }
        _clearTarget()
    }

    Timer {
        id:             targetTimeout
        interval:       15000
        onTriggered:    _root._clearTarget()
    }

    Timer {
        id:             modeChangeGrace
        interval:       3000
    }

    Connections {
        target: _root._activeVehicle ? _root._activeVehicle.altitudeRelative : null
        function onRawValueChanged() {
            if (!isNaN(_root._targetAlt) && Math.abs(_root._activeVehicle.altitudeRelative.rawValue - _root._targetAlt) < 0.5) {
                _root._clearTarget()
            }
        }
    }

    QGCPalette { id: qgcPal; colorGroupEnabled: true }

    ColumnLayout {
        id:                 buttonColumn
        anchors.centerIn:   parent
        spacing:            _root._margin

        QGCLabel {
            Layout.alignment:   Qt.AlignHCenter
            text:               isNaN(_root._targetAlt) ?
                                    qsTr("Alt, m") :
                                    qsTr("To %1 m").arg(_root._targetAlt.toFixed(0))
        }

        Repeater {
            model: [ 10, 5, -5, -10 ]

            QGCButton {
                Layout.fillWidth:   true
                text:               (modelData > 0 ? "+" : "") + modelData
                pointSize:          ScreenTools.largeFontPointSize
                heightFactor:       0.7
                onClicked:          _root._changeAltitude(modelData)
            }
        }
    }
}
