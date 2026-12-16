# N8Cord 0.4.5 – Discord-Client fürs Nokia N8 (Symbian Belle / Reborn): Text-Chat + Sprachkanäle
# Bauen mit Qt SDK 1.2.1, Ziel "Symbian Belle" (Qt 4.7.4, Qt Mobility 1.2), Release.
# Gegenstelle: Ordner server/ (n8-discord) auf dem VPS – siehe LIESMICH.md

TARGET = N8Cord
TEMPLATE = app
VERSION = 0.4.5

QT += network declarative
CONFIG += mobility
MOBILITY += multimedia

INCLUDEPATH += src
SOURCES += src/main.cpp src/link.cpp src/imgserver.cpp src/uploader.cpp src/voiceaudio.cpp src/nativespeaker.cpp src/adpcm.cpp \
           src/apphelper.cpp src/logger.cpp src/n8proto.cpp src/n8random.cpp src/tweetnacl.c
HEADERS += src/link.h src/imgserver.h src/uploader.h src/voiceaudio.h src/nativespeaker.h src/adpcm.h src/apphelper.h src/logger.h \
           src/n8proto.h src/serverkey.h src/tweetnacl.h
RESOURCES += qml.qrc
OTHER_FILES += qml/*.qml qml/pages/*.qml qml/components/*.qml qml/js/*.js LIESMICH.md

symbian {
    # UID aus dem freien Testbereich (0xE0000000-0xEFFFFFFF), selbstsigniert
    TARGET.UID3 = 0xE6F81AC0
    # NetworkServices = Internet, UserEnvironment = Mikrofon; alle selbstsigniert erlaubt
    TARGET.CAPABILITY += NetworkServices UserEnvironment LocalServices
    TARGET.EPOCHEAPSIZE = 0x40000 0x4000000
    TARGET.EPOCSTACKSIZE = 0x14000

    # Zufall (TRandom), Vibration, App vor/zurück
    LIBS += -lrandom -lhwrmvibraclient -lapgrfx -lws32 -lcone -leikcore

    # Banner oben wie beim Messenger – nur wenn das SDK den Header hat
    SDKINC = $${EPOCROOT}epoc32/include
    exists($$SDKINC/platform/mw/akndiscreetpopup.h)|exists($$SDKINC/mw/akndiscreetpopup.h)|exists($$SDKINC/akndiscreetpopup.h) {
        DEFINES += N8C_BANNER
        LIBS += -lavkon
        message("N8Cord: Banner-Benachrichtigung eingebaut")
    } else {
        message("N8Cord: akndiscreetpopup.h fehlt im SDK - nur Vibration als Hinweis")
    }
    # Ton direkt über Symbian (laut, Lautsprecher wählbar)
    LIBS += -lmediaclientaudiostream
    exists($$SDKINC/AudioOutput.h)|exists($$SDKINC/mw/AudioOutput.h)|exists($$SDKINC/platform/mw/AudioOutput.h)|exists($$SDKINC/audiooutput.h)|exists($$SDKINC/mw/audiooutput.h) {
        DEFINES += N8C_ROUTING
        LIBS += -laudiooutputrouting
        message("N8Cord: Lautsprecher-Umschaltung eingebaut")
    } else {
        message("N8Cord: AudioOutput.h fehlt im SDK - Ausgabe wie vom System gewählt")
    }
    INCLUDEPATH += /epoc32/include/mw /epoc32/include/platform /epoc32/include/platform/mw

    DEPLOYMENT.display_name = "N8Cord"
    ICON = N8Cord.svg
    vendorinfo = "%{\"Aaron\"}" ":\"Aaron\""
    n8c_deployment.pkg_prerules += vendorinfo
    DEPLOYMENT += n8c_deployment
}
