OPTION _EXPLICIT
_TITLE "BATTLEZONE - QB64-PE Starter"

CONST SCREEN_W = 1024
CONST SCREEN_H = 768
CONST PI = 3.14159265
CONST FOV = 880
CONST NEAR_CLIP = 2.5

SCREEN _NEWIMAGE(SCREEN_W, SCREEN_H, 32)
_PRINTMODE _KEEPBACKGROUND

' --- Data Structures ---
TYPE Vec3
    x AS SINGLE
    y AS SINGLE
    z AS SINGLE
END TYPE

TYPE Edge
    v1 AS INTEGER
    v2 AS INTEGER
END TYPE

TYPE WorldObj
    active AS INTEGER
    objType AS INTEGER ' 1 = Cube, 2 = Pyramid, 3 = Enemy Tank
    x AS SINGLE
    y AS SINGLE
    z AS SINGLE
    angle AS SINGLE
    TurretAngle AS SINGLE
    radius AS SINGLE
    fireTimer AS SINGLE
END TYPE

TYPE Bullet
    active AS INTEGER
    isEnemy AS INTEGER
    x AS SINGLE
    y AS SINGLE
    z AS SINGLE
    vx AS SINGLE
    vz AS SINGLE
    life AS SINGLE
END TYPE

TYPE DebrisPiece
    active AS INTEGER
    x AS SINGLE
    y AS SINGLE
    z AS SINGLE
    vx AS SINGLE
    vy AS SINGLE
    vz AS SINGLE
    angle AS SINGLE
    vAngle AS SINGLE
    size AS SINGLE
    life AS INTEGER
    maxLife AS INTEGER
END TYPE

TYPE SparkPiece
    active AS INTEGER
    x AS SINGLE
    y AS SINGLE
    z AS SINGLE
    vx AS SINGLE
    vy AS SINGLE
    vz AS SINGLE
    life AS INTEGER
END TYPE

TYPE LavaSpark
    active AS INTEGER
    segOffset AS SINGLE ' Horizontal offset relative to mountain segment 6
    height AS SINGLE ' Height above horizon line
    vSeg AS SINGLE ' Horizontal velocity (in segments per frame)
    vHeight AS SINGLE ' Vertical velocity (pixels per frame)
    life AS INTEGER
END TYPE

DIM SHARED Lava(1 TO 30) AS LavaSpark

DIM SHARED Sparks(1 TO 40) AS SparkPiece
DIM SHARED SndRicochet AS LONG

DIM SHARED Debris(1 TO 40) AS DebrisPiece

' --- 3D Model Arrays ---
DIM SHARED CubeV(1 TO 8) AS Vec3, CubeE(1 TO 12) AS Edge
DIM SHARED PyrV(1 TO 5) AS Vec3, PyrE(1 TO 8) AS Edge

DIM SHARED TankV(1 TO 18) AS Vec3, TankE(1 TO 25) AS Edge

DIM SHARED Mountains(0 TO 36) AS SINGLE

' --- Game State Variables ---
DIM SHARED PlayerX AS SINGLE, PlayerZ AS SINGLE, PlayerAngle AS SINGLE
DIM SHARED MotionBlocked AS INTEGER, Score AS LONG

DIM SHARED PlayerLives AS INTEGER, HitTimer AS INTEGER, GameOver AS INTEGER

DIM SHARED NextBonusScore AS LONG, BonusBannerTimer AS INTEGER
DIM SHARED SndExtraLife AS LONG

TYPE HighScoreEntry
    initials AS STRING * 3
    pts AS LONG
END TYPE

DIM SHARED GameState AS INTEGER ' 0 = Attract Title, 1 = Playing, 2 = Game Over
DIM SHARED HighScores(1 TO 5) AS HighScoreEntry
DIM SHARED NewHighIndex AS INTEGER, EntryCharPos AS INTEGER

DIM SHARED Objects(1 TO 27) AS WorldObj
DIM SHARED Bullets(1 TO 10) AS Bullet
' --- Sound Handles ---
DIM SHARED SndEngine AS LONG, SndEngineDrive AS LONG, SndFire AS LONG, SndBoom AS LONG, SndPing AS LONG
DIM SHARED IsMoving AS INTEGER

DIM SHARED UfoV(1 TO 14) AS Vec3, UfoE(1 TO 24) AS Edge
DIM SHARED MissV(1 TO 9) AS Vec3, MissE(1 TO 14) AS Edge

DIM SHARED SuperV(1 TO 18) AS Vec3, SuperE(1 TO 25) AS Edge

DIM SHARED SndUFO AS LONG, SndAlert AS LONG


InitModels
InitWorld
InitSounds
LoadHighScores
GameState = 0

' --- Main Game Loop ---

DO
    _LIMIT 60
    CLS , _RGB32(0, 8, 0)

    SELECT CASE GameState
        CASE 0 ' --- ATTRACT MODE / TITLE SCREEN ---
            _SNDVOL SndEngine, 0.0
            _SNDVOL SndEngineDrive, 0.0

            ' Slowly pan camera & spin showcase tank in front of player
            PlayerAngle = PlayerAngle + 0.004
            IF PlayerAngle >= PI * 2 THEN PlayerAngle = PlayerAngle - PI * 2

            Objects(21).active = -1
            Objects(21).objType = 6 ' Showcase Supertank
            Objects(21).x = PlayerX + SIN(PlayerAngle) * 18
            Objects(21).z = PlayerZ + COS(PlayerAngle) * 18
            Objects(21).angle = Objects(21).angle + 0.02
            Objects(21).TurretAngle = Objects(21).TurretAngle - 0.015

            DrawHorizonAndMountains
            DrawGroundGrid
            DrawWorldObjects
            DrawTitleScreen

            ' Press ENTER or SPACE to Start Game
            IF _KEYDOWN(13) OR _KEYDOWN(32) THEN
                WHILE _KEYDOWN(13) OR _KEYDOWN(32): _LIMIT 60: WEND ' Wait for key release
                InitWorld
                GameState = 1
            END IF

        CASE 1 ' --- ACTIVE GAMEPLAY ---
            IF HitTimer > 0 THEN
                HitTimer = HitTimer - 1
                _SNDVOL SndEngine, 0.0
                _SNDVOL SndEngineDrive, 0.0
                IF HitTimer = 0 THEN
                    PlayerLives = PlayerLives - 1
                    IF PlayerLives <= 0 THEN
                        CheckHighScore
                        GameState = 2
                    ELSE
                        DIM bIdx AS INTEGER
                        FOR bIdx = 1 TO 10: Bullets(bIdx).active = 0: NEXT bIdx
                        Objects(21).active = 0
                        Objects(21).x = PlayerX + (RND - 0.5) * 140
                        Objects(21).z = PlayerZ + 80
                    END IF
                END IF
            ELSE
                UpdatePlayer
                UpdateAI
                UpdateBullets
            END IF

            UpdateDebris
            UpdateSparks
            DrawHorizonAndMountains
            DrawGroundGrid
            DrawWorldObjects
            DrawBullets
            DrawDebris
            DrawSparks
            DrawHUD

        CASE 2 ' --- GAME OVER & HIGH SCORE ENTRY ---
            _SNDVOL SndEngine, 0.0
            _SNDVOL SndEngineDrive, 0.0
            UpdateDebris

            DrawHorizonAndMountains
            DrawWorldObjects
            DrawDebris
            DrawHUD
            DrawGameOverOverlay
    END SELECT

    _DISPLAY
LOOP UNTIL _KEYDOWN(27)
SYSTEM




' =========================================================================
' INITIALIZATION
' =========================================================================
SUB InitModels
    ' --- Cube Model (Size 6x6x6) ---
    CubeV(1).x = -3: CubeV(1).y = 0: CubeV(1).z = -3
    CubeV(2).x = 3: CubeV(2).y = 0: CubeV(2).z = -3
    CubeV(3).x = 3: CubeV(3).y = 0: CubeV(3).z = 3
    CubeV(4).x = -3: CubeV(4).y = 0: CubeV(4).z = 3
    CubeV(5).x = -3: CubeV(5).y = 6: CubeV(5).z = -3
    CubeV(6).x = 3: CubeV(6).y = 6: CubeV(6).z = -3
    CubeV(7).x = 3: CubeV(7).y = 6: CubeV(7).z = 3
    CubeV(8).x = -3: CubeV(8).y = 6: CubeV(8).z = 3

    CubeE(1).v1 = 1: CubeE(1).v2 = 2: CubeE(2).v1 = 2: CubeE(2).v2 = 3
    CubeE(3).v1 = 3: CubeE(3).v2 = 4: CubeE(4).v1 = 4: CubeE(4).v2 = 1
    CubeE(5).v1 = 5: CubeE(5).v2 = 6: CubeE(6).v1 = 6: CubeE(6).v2 = 7
    CubeE(7).v1 = 7: CubeE(7).v2 = 8: CubeE(8).v1 = 8: CubeE(8).v2 = 5
    CubeE(9).v1 = 1: CubeE(9).v2 = 5: CubeE(10).v1 = 2: CubeE(10).v2 = 6
    CubeE(11).v1 = 3: CubeE(11).v2 = 7: CubeE(12).v1 = 4: CubeE(12).v2 = 8

    ' --- Pyramid Model ---
    PyrV(1).x = -3.5: PyrV(1).y = 0: PyrV(1).z = -3.5
    PyrV(2).x = 3.5: PyrV(2).y = 0: PyrV(2).z = -3.5
    PyrV(3).x = 3.5: PyrV(3).y = 0: PyrV(3).z = 3.5
    PyrV(4).x = -3.5: PyrV(4).y = 0: PyrV(4).z = 3.5
    PyrV(5).x = 0: PyrV(5).y = 7: PyrV(5).z = 0

    PyrE(1).v1 = 1: PyrE(1).v2 = 2: PyrE(2).v1 = 2: PyrE(2).v2 = 3
    PyrE(3).v1 = 3: PyrE(3).v2 = 4: PyrE(4).v1 = 4: PyrE(4).v2 = 1
    PyrE(5).v1 = 1: PyrE(5).v2 = 5: PyrE(6).v1 = 2: PyrE(6).v2 = 5
    PyrE(7).v1 = 3: PyrE(7).v2 = 5: PyrE(8).v1 = 4: PyrE(8).v2 = 5

    ' --- Enemy Tank Model (Hull: 1-8, Full 3D Flush Turret: 9-18) ---
    ' Hull Base (1-4)
    TankV(1).x = -2.2: TankV(1).y = 0: TankV(1).z = -3.2
    TankV(2).x = 2.2: TankV(2).y = 0: TankV(2).z = -3.2
    TankV(3).x = 2.2: TankV(3).y = 0: TankV(3).z = 3.2
    TankV(4).x = -2.2: TankV(4).y = 0: TankV(4).z = 3.2
    ' Hull Top Deck (5-8 at y = 1.6)
    TankV(5).x = -1.8: TankV(5).y = 1.6: TankV(5).z = -2.5
    TankV(6).x = 1.8: TankV(6).y = 1.6: TankV(6).z = -2.5
    TankV(7).x = 1.8: TankV(7).y = 1.6: TankV(7).z = 2.5
    TankV(8).x = -1.8: TankV(8).y = 1.6: TankV(8).z = 2.5

    ' Turret Base Ring (9-12, resting flush on hull deck at y = 1.6)
    TankV(9).x = -1.2: TankV(9).y = 1.6: TankV(9).z = -1.4
    TankV(10).x = 1.2: TankV(10).y = 1.6: TankV(10).z = -1.4
    TankV(11).x = 1.0: TankV(11).y = 1.6: TankV(11).z = 1.4
    TankV(12).x = -1.0: TankV(12).y = 1.6: TankV(12).z = 1.4
    ' Turret Roof Ring (13-16 at y = 2.5)
    TankV(13).x = -0.9: TankV(13).y = 2.5: TankV(13).z = -1.1
    TankV(14).x = 0.9: TankV(14).y = 2.5: TankV(14).z = -1.1
    TankV(15).x = 0.7: TankV(15).y = 2.5: TankV(15).z = 1.1
    TankV(16).x = -0.7: TankV(16).y = 2.5: TankV(16).z = 1.1
    ' Cannon Barrel (17-18)
    TankV(17).x = 0: TankV(17).y = 2.1: TankV(17).z = 1.25
    TankV(18).x = 0: TankV(18).y = 2.1: TankV(18).z = 5.4

    ' Hull Edges (1-12)
    TankE(1).v1 = 1: TankE(1).v2 = 2: TankE(2).v1 = 2: TankE(2).v2 = 3
    TankE(3).v1 = 3: TankE(3).v2 = 4: TankE(4).v1 = 4: TankE(4).v2 = 1
    TankE(5).v1 = 5: TankE(5).v2 = 6: TankE(6).v1 = 6: TankE(6).v2 = 7
    TankE(7).v1 = 7: TankE(7).v2 = 8: TankE(8).v1 = 8: TankE(8).v2 = 5
    TankE(9).v1 = 1: TankE(9).v2 = 5: TankE(10).v1 = 2: TankE(10).v2 = 6
    TankE(11).v1 = 3: TankE(11).v2 = 7: TankE(12).v1 = 4: TankE(12).v2 = 8
    ' Full 3D Turret & Barrel Edges (13-25)
    TankE(13).v1 = 9: TankE(13).v2 = 10: TankE(14).v1 = 10: TankE(14).v2 = 11
    TankE(15).v1 = 11: TankE(15).v2 = 12: TankE(16).v1 = 12: TankE(16).v2 = 9
    TankE(17).v1 = 13: TankE(17).v2 = 14: TankE(18).v1 = 14: TankE(18).v2 = 15
    TankE(19).v1 = 15: TankE(19).v2 = 16: TankE(20).v1 = 16: TankE(20).v2 = 13
    TankE(21).v1 = 9: TankE(21).v2 = 13: TankE(22).v1 = 10: TankE(22).v2 = 14
    TankE(23).v1 = 11: TankE(23).v2 = 15: TankE(24).v1 = 12: TankE(24).v2 = 16
    TankE(25).v1 = 17: TankE(25).v2 = 18

    ' --- Supertank Model (Hull: 1-8, Full 3D Sleek Flush Turret: 9-18) ---
    ' Lower Chassis (1-4)
    SuperV(1).x = -2.6: SuperV(1).y = 0: SuperV(1).z = -3.8
    SuperV(2).x = 2.6: SuperV(2).y = 0: SuperV(2).z = -3.8
    SuperV(3).x = 2.4: SuperV(3).y = 0: SuperV(3).z = 4.0
    SuperV(4).x = -2.4: SuperV(4).y = 0: SuperV(4).z = 4.0
    ' Upper Deck (5-8 at y = 1.3)
    SuperV(5).x = -2.1: SuperV(5).y = 1.3: SuperV(5).z = -3.2
    SuperV(6).x = 2.1: SuperV(6).y = 1.3: SuperV(6).z = -3.2
    SuperV(7).x = 1.4: SuperV(7).y = 1.3: SuperV(7).z = 3.4
    SuperV(8).x = -1.4: SuperV(8).y = 1.3: SuperV(8).z = 3.4

    ' Sleek Turret Base Ring (9-12, resting flush on deck at y = 1.3)
    SuperV(9).x = -1.4: SuperV(9).y = 1.3: SuperV(9).z = -1.7
    SuperV(10).x = 1.4: SuperV(10).y = 1.3: SuperV(10).z = -1.7
    SuperV(11).x = 0.9: SuperV(11).y = 1.3: SuperV(11).z = 1.6
    SuperV(12).x = -0.9: SuperV(12).y = 1.3: SuperV(12).z = 1.6
    ' Sleek Low-Profile Turret Roof (13-16 at y = 2.1)
    SuperV(13).x = -1.0: SuperV(13).y = 2.1: SuperV(13).z = -1.3
    SuperV(14).x = 1.0: SuperV(14).y = 2.1: SuperV(14).z = -1.3
    SuperV(15).x = 0.6: SuperV(15).y = 2.0: SuperV(15).z = 1.2
    SuperV(16).x = -0.6: SuperV(16).y = 2.0: SuperV(16).z = 1.2
    ' Extended Cannon Barrel (17-18)
    SuperV(17).x = 0: SuperV(17).y = 1.7: SuperV(17).z = 1.4
    SuperV(18).x = 0: SuperV(18).y = 1.7: SuperV(18).z = 6.0

    ' Hull Edges (1-12)
    SuperE(1).v1 = 1: SuperE(1).v2 = 2: SuperE(2).v1 = 2: SuperE(2).v2 = 3
    SuperE(3).v1 = 3: SuperE(3).v2 = 4: SuperE(4).v1 = 4: SuperE(4).v2 = 1
    SuperE(5).v1 = 5: SuperE(5).v2 = 6: SuperE(6).v1 = 6: SuperE(6).v2 = 7
    SuperE(7).v1 = 7: SuperE(7).v2 = 8: SuperE(8).v1 = 8: SuperE(8).v2 = 5
    SuperE(9).v1 = 1: SuperE(9).v2 = 5: SuperE(10).v1 = 2: SuperE(10).v2 = 6
    SuperE(11).v1 = 3: SuperE(11).v2 = 7: SuperE(12).v1 = 4: SuperE(12).v2 = 8
    ' Full 3D Sleek Turret & Barrel Edges (13-25)
    SuperE(13).v1 = 9: SuperE(13).v2 = 10: SuperE(14).v1 = 10: SuperE(14).v2 = 11
    SuperE(15).v1 = 11: SuperE(15).v2 = 12: SuperE(16).v1 = 12: SuperE(16).v2 = 9
    SuperE(17).v1 = 13: SuperE(17).v2 = 14: SuperE(18).v1 = 14: SuperE(18).v2 = 15
    SuperE(19).v1 = 15: SuperE(19).v2 = 16: SuperE(20).v1 = 16: SuperE(20).v2 = 13
    SuperE(21).v1 = 9: SuperE(21).v2 = 13: SuperE(22).v1 = 10: SuperE(22).v2 = 14
    SuperE(23).v1 = 11: SuperE(23).v2 = 15: SuperE(24).v1 = 12: SuperE(24).v2 = 16
    SuperE(25).v1 = 17: SuperE(25).v2 = 18


    ' --- Mountain Ridge Heights (36 segments = 360 degrees) ---
    DIM i AS INTEGER
    RANDOMIZE TIMER
    FOR i = 0 TO 35
        Mountains(i) = 12 + RND * 28
    NEXT i

    ' Clear low foothills flanking the volcano (Segments 2 to 9)
    Mountains(2) = 12
    Mountains(3) = 16
    ' Steep single volcanic cone with a flat summit crater rim (Segments 5 -> 6)
    Mountains(4) = 55 ' Left lower cone slope
    Mountains(5) = 105 ' Left edge of flat volcano summit
    Mountains(6) = 105 ' Right edge of flat volcano summit (horizontal crater rim!)
    Mountains(7) = 55 ' Right lower cone slope
    Mountains(8) = 16
    Mountains(9) = 12
    Mountains(36) = Mountains(0)


    ' --- Bonus UFO Model (Classic Atari Flying Saucer) ---
    ' Lower Rim (6 points) & Upper Rim (6 points) + Top/Bottom Caps
    DIM a AS SINGLE, k AS INTEGER
    FOR k = 1 TO 6
        a = (k - 1) * (PI * 2 / 6)
        UfoV(k).x = SIN(a) * 3.8: UfoV(k).y = 2.8: UfoV(k).z = COS(a) * 3.8
        UfoV(k + 6).x = SIN(a) * 1.8: UfoV(k + 6).y = 4.2: UfoV(k + 6).z = COS(a) * 1.8
    NEXT k
    UfoV(13).x = 0: UfoV(13).y = 1.8: UfoV(13).z = 0 ' Bottom center
    UfoV(14).x = 0: UfoV(14).y = 5.0: UfoV(14).z = 0 ' Top dome peak

    FOR k = 1 TO 6
        DIM nxt AS INTEGER
        nxt = (k MOD 6) + 1
        UfoE(k).v1 = k: UfoE(k).v2 = nxt ' Outer rim
        UfoE(k + 6).v1 = k + 6: UfoE(k + 6).v2 = nxt + 6 ' Upper deck
        UfoE(k + 12).v1 = k: UfoE(k + 12).v2 = k + 6 ' Sloped hull
        UfoE(k + 18).v1 = k: UfoE(k + 18).v2 = 13 ' Bottom cone
    NEXT k

    ' --- Guided Missile Model (Dart + Tail Fins) ---
    MissV(1).x = 0: MissV(1).y = 1.8: MissV(1).z = 3.5 ' Nose cone tip
    MissV(2).x = -0.6: MissV(2).y = 2.3: MissV(2).z = 1.0 ' Body front top-left
    MissV(3).x = 0.6: MissV(3).y = 2.3: MissV(3).z = 1.0 ' Body front top-right
    MissV(4).x = 0.6: MissV(4).y = 1.3: MissV(4).z = 1.0 ' Body front bot-right
    MissV(5).x = -0.6: MissV(5).y = 1.3: MissV(5).z = 1.0 ' Body front bot-left
    MissV(6).x = -1.6: MissV(6).y = 2.8: MissV(6).z = -2.8 ' Fin top-left
    MissV(7).x = 1.6: MissV(7).y = 2.8: MissV(7).z = -2.8 ' Fin top-right
    MissV(8).x = 1.6: MissV(8).y = 0.8: MissV(8).z = -2.8 ' Fin bot-right
    MissV(9).x = -1.6: MissV(9).y = 0.8: MissV(9).z = -2.8 ' Fin bot-left

    MissE(1).v1 = 1: MissE(1).v2 = 2: MissE(2).v1 = 1: MissE(2).v2 = 3
    MissE(3).v1 = 1: MissE(3).v2 = 4: MissE(4).v1 = 1: MissE(4).v2 = 5
    MissE(5).v1 = 2: MissE(5).v2 = 3: MissE(6).v1 = 3: MissE(6).v2 = 4
    MissE(7).v1 = 4: MissE(7).v2 = 5: MissE(8).v1 = 5: MissE(8).v2 = 2
    MissE(9).v1 = 2: MissE(9).v2 = 6: MissE(10).v1 = 3: MissE(10).v2 = 7
    MissE(11).v1 = 4: MissE(11).v2 = 8: MissE(12).v1 = 5: MissE(12).v2 = 9
    MissE(13).v1 = 6: MissE(13).v2 = 8: MissE(14).v1 = 7: MissE(14).v2 = 9


END SUB

SUB InitWorld
    PlayerX = 0: PlayerZ = 0: PlayerAngle = 0
    PlayerLives = 3
    HitTimer = 0
    GameOver = 0
    Score = 0
    Score = 0
    NextBonusScore = 15000
    BonusBannerTimer = 0

    DIM i AS INTEGER, j AS INTEGER, validSpot AS INTEGER, tries AS INTEGER
    DIM dx AS SINGLE, dz AS SINGLE

    FOR i = 1 TO 20
        Objects(i).active = -1
        Objects(i).objType = (i MOD 2) + 1 ' Alternate Cubes & Pyramids
        Objects(i).y = 0
        Objects(i).angle = RND * PI * 2
        Objects(i).radius = 4.2

        tries = 0
        DO
            validSpot = -1
            Objects(i).x = (RND - 0.5) * 260
            Objects(i).z = (RND - 0.5) * 260

            ' 1. Keep player spawn area clear (at least 25 units from 0,0)
            IF SQR(Objects(i).x ^ 2 + Objects(i).z ^ 2) < 25.0 THEN
                validSpot = 0
            END IF

            ' 2. Keep clear of all previously placed Cubes & Pyramids (1 to i - 1)
            IF validSpot THEN
                FOR j = 1 TO i - 1
                    dx = Objects(i).x - Objects(j).x
                    dz = Objects(i).z - Objects(j).z
                    IF SQR(dx * dx + dz * dz) < (Objects(i).radius + Objects(j).radius + 7.5) THEN
                        validSpot = 0
                        EXIT FOR
                    END IF
                NEXT j
            END IF

            tries = tries + 1
        LOOP UNTIL validSpot OR tries > 100
    NEXT i

    ' Spawn Enemy Tank
    Objects(21).active = -1
    Objects(21).objType = 3
    Objects(21).x = 0
    Objects(21).z = 55
    Objects(21).angle = PI
    Objects(21).radius = 3.5
    Objects(21).fireTimer = 120
END SUB

' =========================================================================
' INPUT & GAME LOGIC
' =========================================================================
SUB UpdatePlayer
    STATIC FireCooldown AS INTEGER
    DIM moveSpeed AS SINGLE, turnSpeed AS SINGLE
    DIM nextX AS SINGLE, nextZ AS SINGLE
    DIM i AS INTEGER, dx AS SINGLE, dz AS SINGLE
    DIM IsMoving AS INTEGER

    moveSpeed = 0.45
    turnSpeed = 0.025
    MotionBlocked = 0
    IsMoving = 0

    ' Turn Left / Right (A/D or Left/Right Arrows)
    IF _KEYDOWN(19200) OR _KEYDOWN(97) OR _KEYDOWN(65) THEN PlayerAngle = PlayerAngle - turnSpeed
    IF _KEYDOWN(19712) OR _KEYDOWN(100) OR _KEYDOWN(68) THEN PlayerAngle = PlayerAngle + turnSpeed

    ' Wrap Angle
    IF PlayerAngle < 0 THEN PlayerAngle = PlayerAngle + PI * 2
    IF PlayerAngle >= PI * 2 THEN PlayerAngle = PlayerAngle - PI * 2

    ' Forward / Backward (W/S or Up/Down Arrows)
    nextX = PlayerX: nextZ = PlayerZ
    IF _KEYDOWN(18432) OR _KEYDOWN(119) OR _KEYDOWN(87) THEN
        nextX = nextX + SIN(PlayerAngle) * moveSpeed
        nextZ = nextZ + COS(PlayerAngle) * moveSpeed
        IsMoving = -1
    END IF
    IF _KEYDOWN(20480) OR _KEYDOWN(115) OR _KEYDOWN(83) THEN
        nextX = nextX - SIN(PlayerAngle) * (moveSpeed * 0.7)
        nextZ = nextZ - COS(PlayerAngle) * (moveSpeed * 0.7)
        IsMoving = -1
    END IF

    ' Crossfade between idle and driving engine loops
    IF IsMoving AND NOT MotionBlocked THEN
        _SNDVOL SndEngine, 0.0
        _SNDVOL SndEngineDrive, 0.55
    ELSE
        _SNDVOL SndEngine, 0.25
        _SNDVOL SndEngineDrive, 0.0
    END IF


    ' Obstacle Collision Check
    FOR i = 1 TO 27
        IF Objects(i).active THEN
            dx = nextX - Objects(i).x
            dz = nextZ - Objects(i).z
            IF SQR(dx * dx + dz * dz) < (Objects(i).radius + 2.5) THEN
                MotionBlocked = -1
                EXIT FOR
            END IF
        END IF
    NEXT i

    IF NOT MotionBlocked THEN
        PlayerX = nextX
        PlayerZ = nextZ
    END IF

    ' Fire Shell (Spacebar)
    IF FireCooldown > 0 THEN FireCooldown = FireCooldown - 1
    IF _KEYDOWN(32) AND FireCooldown = 0 THEN
        SpawnBullet 0, PlayerX + SIN(PlayerAngle) * 3, PlayerZ + COS(PlayerAngle) * 3, PlayerAngle
        _SNDPLAYCOPY SndFire
        FireCooldown = 35
    END IF
END SUB


SUB UpdateAI
    STATIC UfoSpawnTimer AS INTEGER, MissileSpawnTimer AS INTEGER, AlertCooldown AS INTEGER
    DIM dx AS SINGLE, dz AS SINGLE, targetAngle AS SINGLE, diff AS SINGLE, dist AS SINGLE


    ' --- 4. Bonus UFO (Slot 23) ---
    IF NOT Objects(23).active THEN
        UfoSpawnTimer = UfoSpawnTimer + 1
        IF UfoSpawnTimer >= 600 THEN ' Appears roughly every 10 seconds
            UfoSpawnTimer = 0
            Objects(23).active = -1
            Objects(23).objType = 5 ' 5 = Bonus UFO
            Objects(23).x = PlayerX - 140
            Objects(23).z = PlayerZ + 65 + (RND - 0.5) * 40
            Objects(23).angle = 0
            Objects(23).radius = 4.0
            Objects(23).fireTimer = 550 ' Despawn timer
        END IF
    ELSE
        ' Spin saucer & drift across the battlefield
        Objects(23).angle = Objects(23).angle + 0.06
        Objects(23).x = Objects(23).x + 0.35
        Objects(23).z = Objects(23).z + SIN(Objects(23).angle * 0.5) * 0.15

        Objects(23).fireTimer = Objects(23).fireTimer - 1
        IF Objects(23).fireTimer MOD 30 = 0 THEN _SNDPLAYCOPY SndUFO
        IF Objects(23).fireTimer <= 0 THEN Objects(23).active = 0
    END IF

    ' --- 1. Spawn Enemy Tank, Supertank, or Guided Missile (With 1.5s Breather) ---
    STATIC RespawnCooldown AS INTEGER

    IF NOT Objects(21).active AND NOT Objects(22).active THEN
        IF RespawnCooldown > 0 THEN
            RespawnCooldown = RespawnCooldown - 1
            EXIT SUB
        END IF

        DIM spawnX AS SINGLE, spawnZ AS SINGLE, validSpot AS INTEGER, chkIdx AS INTEGER
        DIM sdx AS SINGLE, sdz AS SINGLE, safetyTries AS INTEGER
        safetyTries = 0

        DO
            validSpot = -1
            spawnX = PlayerX + (RND - 0.5) * 260
            spawnZ = PlayerZ + (RND - 0.5) * 260

            ' Ensure enemy spawns well out on the horizon (at least 90 units away)
            sdx = spawnX - PlayerX
            sdz = spawnZ - PlayerZ
            IF SQR(sdx * sdx + sdz * sdz) < 90.0 THEN validSpot = 0

            ' Ensure spawn point does not overlap any Cube or Pyramid (Slots 1 to 20)
            IF validSpot THEN
                FOR chkIdx = 1 TO 20
                    IF Objects(chkIdx).active THEN
                        sdx = spawnX - Objects(chkIdx).x
                        sdz = spawnZ - Objects(chkIdx).z
                        IF SQR(sdx * sdx + sdz * sdz) < (Objects(chkIdx).radius + 5.5) THEN
                            validSpot = 0
                            EXIT FOR
                        END IF
                    END IF
                NEXT chkIdx
            END IF

            safetyTries = safetyTries + 1
        LOOP UNTIL validSpot OR safetyTries > 80

        MissileSpawnTimer = MissileSpawnTimer + 1
        ' Every 3rd enemy spawn is a Guided Missile instead of a Tank
        IF MissileSpawnTimer >= 3 THEN
            MissileSpawnTimer = 0
            Objects(22).active = -1
            Objects(22).objType = 4 ' 4 = Guided Missile
            Objects(22).x = spawnX
            Objects(22).z = spawnZ
            Objects(22).angle = _ATAN2(PlayerX - spawnX, PlayerZ - spawnZ)
            Objects(22).radius = 2.8
            Objects(22).fireTimer = 0
            _SNDPLAYCOPY SndAlert
        ELSE
            Objects(21).active = -1
            ' Spawn Supertank once score reaches 3,000+ (65% chance)
            IF Score >= 3000 AND RND < 0.65 THEN
                Objects(21).objType = 6 ' 6 = Supertank
                Objects(21).fireTimer = 70
            ELSE
                Objects(21).objType = 3 ' 3 = Standard Tank
                Objects(21).fireTimer = 120
            END IF
            Objects(21).x = spawnX
            Objects(21).z = spawnZ
            Objects(21).angle = _ATAN2(PlayerX - spawnX, PlayerZ - spawnZ)
            Objects(21).TurretAngle = Objects(21).angle
        END IF

        ' Arm the 90-frame (~1.5 sec) delay for the NEXT time an enemy is destroyed
        RespawnCooldown = 90
    END IF


    ' --- 2. Enemy Tank / Supertank Movement, Obstacle Avoidance & Firing (Slot 21) ---
    IF Objects(21).active THEN
        dx = PlayerX - Objects(21).x
        dz = PlayerZ - Objects(21).z
        dist = SQR(dx * dx + dz * dz)

        ' Desired vector toward player (normalized)
        DIM goalX AS SINGLE, goalZ AS SINGLE
        IF dist > 0.01 THEN
            goalX = dx / dist
            goalZ = dz / dist
        END IF

        ' Add repulsion vectors from nearby obstacles (Slots 1 to 20)
        DIM obsIdx AS INTEGER, odx AS SINGLE, odz AS SINGLE, oDist AS SINGLE, push AS SINGLE
        FOR obsIdx = 1 TO 20
            IF Objects(obsIdx).active THEN
                odx = Objects(21).x - Objects(obsIdx).x
                odz = Objects(21).z - Objects(obsIdx).z
                oDist = SQR(odx * odx + odz * odz)
                IF oDist < 18.0 AND oDist > 0.01 THEN
                    push = ((18.0 - oDist) / 18.0) * 2.2
                    goalX = goalX + (odx / oDist) * push
                    goalZ = goalZ + (odz / oDist) * push
                END IF
            END IF
        NEXT obsIdx

        ' Compute steered target angle
        targetAngle = _ATAN2(goalX, goalZ)
        diff = targetAngle - Objects(21).angle
        WHILE diff > PI: diff = diff - PI * 2: WEND
        WHILE diff < -PI: diff = diff + PI * 2: WEND

        ' Scale stats for Supertank (Type 6) vs Standard Tank (Type 3)
        DIM eTurnSpeed AS SINGLE, eMoveSpeed AS SINGLE, eReload AS INTEGER, stopDist AS SINGLE
        IF Objects(21).objType = 6 THEN
            eTurnSpeed = 0.036
            eMoveSpeed = 0.32
            eReload = 75
            stopDist = 25
        ELSE
            eTurnSpeed = 0.02
            eMoveSpeed = 0.18
            eReload = 150
            stopDist = 35
        END IF

        ' Rotate toward steered direction
        IF ABS(diff) > 0.03 THEN
            Objects(21).angle = Objects(21).angle + SGN(diff) * eTurnSpeed
        END IF

        ' Drive forward if outside stopping distance and path ahead is clear
        IF dist > stopDist AND ABS(diff) < 0.8 THEN
            DIM nextEX AS SINGLE, nextEZ AS SINGLE, blocked AS INTEGER
            nextEX = Objects(21).x + SIN(Objects(21).angle) * eMoveSpeed
            nextEZ = Objects(21).z + COS(Objects(21).angle) * eMoveSpeed
            blocked = 0

            FOR obsIdx = 1 TO 20
                IF Objects(obsIdx).active THEN
                    odx = nextEX - Objects(obsIdx).x
                    odz = nextEZ - Objects(obsIdx).z
                    IF SQR(odx * odx + odz * odz) < (Objects(obsIdx).radius + Objects(21).radius) THEN
                        blocked = -1
                        EXIT FOR
                    END IF
                END IF
            NEXT obsIdx

            IF NOT blocked THEN
                Objects(21).x = nextEX
                Objects(21).z = nextEZ
            END IF
        END IF

        ' Independently rotate turret toward player
        DIM aimAngle AS SINGLE, aimDiff AS SINGLE, turretSpeed AS SINGLE
        aimAngle = _ATAN2(dx, dz)
        aimDiff = aimAngle - Objects(21).TurretAngle
        WHILE aimDiff > PI: aimDiff = aimDiff - PI * 2: WEND
        WHILE aimDiff < -PI: aimDiff = aimDiff + PI * 2: WEND

        IF Objects(21).objType = 6 THEN turretSpeed = 0.045 ELSE turretSpeed = 0.025
        IF ABS(aimDiff) > 0.02 THEN
            Objects(21).TurretAngle = Objects(21).TurretAngle + SGN(aimDiff) * turretSpeed
        END IF

        ' Fire along turretAngle when locked on AND line-of-sight is clear
        IF ABS(aimDiff) < 0.06 AND HasLineOfSight(Objects(21).x, Objects(21).z, PlayerX, PlayerZ) THEN
            Objects(21).fireTimer = Objects(21).fireTimer - 1
            IF Objects(21).fireTimer <= 0 THEN
                SpawnBullet -1, Objects(21).x + SIN(Objects(21).TurretAngle) * 6.2, Objects(21).z + COS(Objects(21).TurretAngle) * 6.2, Objects(21).TurretAngle
                Objects(21).fireTimer = eReload
            END IF
        END IF

    END IF

    ' --- 3. Guided Missile (Slot 22) ---
    IF Objects(22).active THEN
        Objects(22).fireTimer = Objects(22).fireTimer + 1
        AlertCooldown = AlertCooldown + 1
        IF AlertCooldown >= 28 THEN
            _SNDPLAYCOPY SndAlert
            AlertCooldown = 0
        END IF

        dx = PlayerX - Objects(22).x
        dz = PlayerZ - Objects(22).z
        dist = SQR(dx * dx + dz * dz)

        ' Homing angle + classic arcade zig-zag weave when far away
        targetAngle = _ATAN2(dx, dz)
        IF dist > 25 THEN
            targetAngle = targetAngle + SIN(Objects(22).fireTimer * 0.12) * 0.45
        END IF

        diff = targetAngle - Objects(22).angle
        WHILE diff > PI: diff = diff - PI * 2: WEND
        WHILE diff < -PI: diff = diff + PI * 2: WEND
        Objects(22).angle = Objects(22).angle + SGN(diff) * 0.045

        ' High-speed pursuit
        Objects(22).x = Objects(22).x + SIN(Objects(22).angle) * 0.58
        Objects(22).z = Objects(22).z + COS(Objects(22).angle) * 0.58

        ' Direct impact with player
        IF dist < 3.2 AND HitTimer = 0 THEN
            Objects(22).active = 0
            HitTimer = 95
            _SNDPLAYCOPY SndBoom
            SpawnExplosion Objects(22).x, Objects(22).z
        END IF
    END IF
END SUB

SUB SpawnBullet (isEnemy AS INTEGER, x AS SINGLE, z AS SINGLE, angle AS SINGLE)
    DIM i AS INTEGER, bulletSpeed AS SINGLE
    ' Slower projectile speed (was 2.2) so players can dodge incoming shells
    IF isEnemy THEN
        bulletSpeed = 1.35
    ELSE
        bulletSpeed = 1.65
    END IF

    FOR i = 1 TO 10
        IF NOT Bullets(i).active THEN
            Bullets(i).active = -1
            Bullets(i).isEnemy = isEnemy
            Bullets(i).x = x
            Bullets(i).y = 2.0
            Bullets(i).z = z
            Bullets(i).vx = SIN(angle) * bulletSpeed
            Bullets(i).vz = COS(angle) * bulletSpeed
            Bullets(i).life = 135 ' Extended lifespan to preserve full range
            EXIT SUB
        END IF
    NEXT i
END SUB



SUB UpdateBullets
    DIM i AS INTEGER, j AS INTEGER, dx AS SINGLE, dz AS SINGLE
    FOR i = 1 TO 10
        IF Bullets(i).active THEN
            Bullets(i).x = Bullets(i).x + Bullets(i).vx
            Bullets(i).z = Bullets(i).z + Bullets(i).vz
            Bullets(i).life = Bullets(i).life - 1
            IF Bullets(i).life <= 0 THEN Bullets(i).active = 0

            ' Check hit against world objects
            FOR j = 1 TO 27
                IF Objects(j).active THEN
                    dx = Bullets(i).x - Objects(j).x
                    dz = Bullets(i).z - Objects(j).z


                    IF SQR(dx * dx + dz * dz) < Objects(j).radius THEN
                        Bullets(i).active = 0
                        IF Objects(j).objType <= 2 THEN
                            ' Hit a Cube or Pyramid -> Spawn 3D Sparks + Ricochet Sound
                            SpawnSparks Bullets(i).x, Bullets(i).z
                            _SNDPLAYCOPY SndRicochet
                        ELSEIF Objects(j).objType >= 3 AND NOT Bullets(i).isEnemy THEN
                            IF Objects(j).objType = 3 THEN Score = Score + 1000
                            IF Objects(j).objType = 4 THEN Score = Score + 2000
                            IF Objects(j).objType = 5 THEN Score = Score + 5000
                            IF Objects(j).objType = 6 THEN Score = Score + 3000

                            ' Check for Bonus Life every 15,000 points
                            IF Score >= NextBonusScore THEN
                                NextBonusScore = NextBonusScore + 15000
                                IF PlayerLives < 5 THEN PlayerLives = PlayerLives + 1
                                BonusBannerTimer = 150
                                _SNDPLAYCOPY SndExtraLife
                            END IF

                            Objects(j).active = 0
                            _SNDPLAYCOPY SndBoom
                            SpawnExplosion Objects(j).x, Objects(j).z
                        END IF
                        EXIT FOR
                    END IF


                END IF
            NEXT j
            ' Check hit against Player Tank
            IF Bullets(i).isEnemy AND HitTimer = 0 THEN
                dx = Bullets(i).x - PlayerX
                dz = Bullets(i).z - PlayerZ
                IF SQR(dx * dx + dz * dz) < 2.8 THEN
                    Bullets(i).active = 0
                    HitTimer = 95 ' ~1.5 seconds of cracked glass freeze
                    _SNDPLAYCOPY SndBoom
                END IF
            END IF



        END IF
    NEXT i
END SUB
' =========================================================================
' 3D WIREFRAME RENDERING & CLIPPING
' =========================================================================


SUB DrawHorizonAndMountains
    DIM horizonY AS INTEGER, i AS INTEGER
    DIM halfFovRad AS SINGLE, fullFovDeg AS SINGLE
    DIM segWidth AS SINGLE, angleOffset AS SINGLE
    DIM x1 AS SINGLE, y1 AS SINGLE, x2 AS SINGLE, y2 AS SINGLE

    horizonY = SCREEN_H \ 2
    LINE (0, horizonY)-(SCREEN_W, horizonY), _RGB32(0, 140, 0)

    ' Exact horizontal FOV matching 3D projection: 2 * ATN((SCREEN_W / 2) / FOV)
    halfFovRad = ATN((SCREEN_W / 2) / FOV)
    fullFovDeg = (halfFovRad * 2) * (180.0 / PI)

    ' Each mountain segment spans 10 degrees (36 segments = 360 degrees)
    segWidth = SCREEN_W / (fullFovDeg / 10.0)
    angleOffset = ((PlayerAngle - halfFovRad) / (PI * 2)) * 36.0

    FOR i = -1 TO INT(fullFovDeg / 10.0) + 2
        DIM idx1 AS INTEGER, idx2 AS INTEGER
        idx1 = (INT(angleOffset) + i + 72) MOD 36
        idx2 = (idx1 + 1) MOD 36

        x1 = (i - (angleOffset - INT(angleOffset))) * segWidth
        y1 = horizonY - Mountains(idx1)
        x2 = x1 + segWidth
        y2 = horizonY - Mountains(idx2)

        DrawVectorLine x1, y1, x2, y2, 0

        ' Volcano flat crater rim & steep cone flank lines
        IF idx1 = 5 THEN
            ' Brighten the flat horizontal crater rim
            DrawVectorLine x1, y1, x2, y2, -1
        ELSEIF idx1 = 4 THEN
            ' Left cone inner ridge
            LINE (x1, y1)-(x2 - segWidth * 0.15, horizonY), _RGB32(0, 140, 0)
        ELSEIF idx1 = 6 THEN
            ' Right cone inner ridge
            LINE (x2, y2)-(x1 + segWidth * 0.15, horizonY), _RGB32(0, 140, 0)
        END IF


    NEXT i

    ' --- Horizon Compass Bearings (Floating cleanly above the mountains & grid) ---
    DIM deg AS INTEGER, bearingRad AS SINGLE, diffRad AS SINGLE, compX AS SINGLE
    DIM compY AS INTEGER, label AS STRING
    compY = horizonY - 135 ' Sits well above the 105px volcano peak (y = 249)
    COLOR _RGB32(0, 210, 0)

    FOR deg = 0 TO 345 STEP 15
        bearingRad = deg * (PI / 180.0)
        diffRad = bearingRad - PlayerAngle
        WHILE diffRad > PI: diffRad = diffRad - PI * 2: WEND
        WHILE diffRad < -PI: diffRad = diffRad + PI * 2: WEND

        IF ABS(diffRad) <= halfFovRad THEN
            compX = (SCREEN_W / 2) + (TAN(diffRad) * FOV)

            SELECT CASE deg
                CASE 0: label = "N"
                CASE 45: label = "NE"
                CASE 90: label = "E"
                CASE 135: label = "SE"
                CASE 180: label = "S"
                CASE 225: label = "SW"
                CASE 270: label = "W"
                CASE 315: label = "NW"
                CASE ELSE: label = ""
            END SELECT

            IF LEN(label) > 0 THEN
                ' Cardinal/intercardinal label above upward-pointing tick mark
                _PRINTSTRING (compX - (LEN(label) * 4), compY - 22), label
                LINE (compX, compY)-(compX, compY - 8), _RGB32(0, 240, 0)
            ELSE
                ' Minor 15-degree tick mark
                LINE (compX, compY)-(compX, compY - 4), _RGB32(0, 150, 0)
            END IF
        END IF
    NEXT deg


    ' --- Erupting Volcano Lava Boulders (Centered on Crater Segment 6) ---
    STATIC EruptTimer AS INTEGER
    DIM k AS INTEGER, lx AS SINGLE, ly AS SINGLE, relSeg AS SINGLE

    EruptTimer = EruptTimer + 1
    IF EruptTimer >= 8 THEN
        EruptTimer = 0
        FOR k = 1 TO 30
            IF NOT Lava(k).active THEN
                Lava(k).active = -1
                Lava(k).segOffset = 5.5 + (RND - 0.5) * 0.5 ' Center of flat summit (between 5 and 6)
                Lava(k).height = 105.0
                Lava(k).vSeg = (RND - 0.5) * 0.045
                Lava(k).vHeight = 1.4 + RND * 1.6
                Lava(k).life = 65 + INT(RND * 35)
                EXIT FOR
            END IF
        NEXT k
    END IF



    FOR k = 1 TO 30
        IF Lava(k).active THEN
            Lava(k).segOffset = Lava(k).segOffset + Lava(k).vSeg
            Lava(k).height = Lava(k).height + Lava(k).vHeight
            Lava(k).vHeight = Lava(k).vHeight - 0.045
            Lava(k).life = Lava(k).life - 1

            IF Lava(k).life <= 0 OR Lava(k).height < 75 THEN
                Lava(k).active = 0
            ELSE
                relSeg = Lava(k).segOffset - angleOffset
                WHILE relSeg < -18: relSeg = relSeg + 36: WEND
                WHILE relSeg > 18: relSeg = relSeg - 36: WEND

                IF relSeg >= -1 AND relSeg <= (fullFovDeg / 10.0) + 1 THEN
                    lx = relSeg * segWidth
                    ly = horizonY - Lava(k).height
                    LINE (lx - 1, ly)-(lx + 1, ly), _RGB32(180, 255, 180)
                    LINE (lx, ly - 1)-(lx, ly + 1), _RGB32(180, 255, 180)
                    PSET (lx - Lava(k).vSeg * 12, ly + Lava(k).vHeight * 1.5), _RGB32(0, 180, 0)
                END IF
            END IF
        END IF
    NEXT k
END SUB

SUB DrawWorldObjects
    DIM i AS INTEGER
    FOR i = 1 TO 27
        IF Objects(i).active THEN
            SELECT CASE Objects(i).objType
                CASE 1: RenderMesh Objects(i), CubeV(), CubeE(), 8, 12, 0
                CASE 2: RenderMesh Objects(i), PyrV(), PyrE(), 5, 8, 0
                CASE 3: RenderMesh Objects(i), TankV(), TankE(), 18, 25, -1
                CASE 4: RenderMesh Objects(i), MissV(), MissE(), 9, 14, -1
                CASE 5: RenderMesh Objects(i), UfoV(), UfoE(), 14, 24, -1
                CASE 6: RenderMesh Objects(i), SuperV(), SuperE(), 18, 25, -1
            END SELECT
        END IF
    NEXT i
END SUB


SUB RenderMesh (obj AS WorldObj, verts() AS Vec3, edges() AS Edge, vCount AS INTEGER, eCount AS INTEGER, bright AS INTEGER)
    DIM camV(1 TO 20) AS Vec3
    DIM i AS INTEGER
    DIM cosObj AS SINGLE, sinObj AS SINGLE
    DIM cosTurret AS SINGLE, sinTurret AS SINGLE
    DIM cosCam AS SINGLE, sinCam AS SINGLE
    DIM wx AS SINGLE, wz AS SINGLE, dx AS SINGLE, dz AS SINGLE
    DIM useTurret AS INTEGER

    cosObj = COS(obj.angle): sinObj = SIN(obj.angle)
    cosTurret = COS(obj.TurretAngle): sinTurret = SIN(obj.TurretAngle)
    cosCam = COS(PlayerAngle): sinCam = SIN(PlayerAngle)

    ' Transform vertices from Local -> World -> Camera Space
    FOR i = 1 TO vCount
        ' Vertices 9+ on Tanks (3) & Supertanks (6) rotate with turretAngle
        useTurret = ((obj.objType = 3 OR obj.objType = 6) AND i >= 9)

        IF useTurret THEN
            wx = verts(i).x * cosTurret + verts(i).z * sinTurret + obj.x
            wz = -verts(i).x * sinTurret + verts(i).z * cosTurret + obj.z
        ELSE
            wx = verts(i).x * cosObj + verts(i).z * sinObj + obj.x
            wz = -verts(i).x * sinObj + verts(i).z * cosObj + obj.z
        END IF

        dx = wx - PlayerX
        dz = wz - PlayerZ

        camV(i).x = dx * cosCam - dz * sinCam
        camV(i).y = verts(i).y - 2.2 ' Camera eye height
        camV(i).z = dx * sinCam + dz * cosCam
    NEXT i

    ' Clip & Project Edges
    FOR i = 1 TO eCount
        ProjectAndDraw3DLine camV(edges(i).v1), camV(edges(i).v2), bright
    NEXT i
END SUB



SUB ProjectAndDraw3DLine (p1 AS Vec3, p2 AS Vec3, bright AS INTEGER)
    DIM a AS Vec3, b AS Vec3, t AS SINGLE
    a = p1: b = p2
    ' Both behind near plane -> Cull
    IF a.z < NEAR_CLIP AND b.z < NEAR_CLIP THEN EXIT SUB
    ' Near-plane clipping
    IF a.z < NEAR_CLIP THEN
        t = (NEAR_CLIP - a.z) / (b.z - a.z)
        a.x = a.x + t * (b.x - a.x)
        a.y = a.y + t * (b.y - a.y)
        a.z = NEAR_CLIP
    ELSEIF b.z < NEAR_CLIP THEN
        t = (NEAR_CLIP - b.z) / (a.z - b.z)
        b.x = b.x + t * (a.x - b.x)
        b.y = b.y + t * (a.y - b.y)
        b.z = NEAR_CLIP
    END IF
    ' Project to 2D screen
    DIM sx1 AS SINGLE, sy1 AS SINGLE, sx2 AS SINGLE, sy2 AS SINGLE
    sx1 = (SCREEN_W / 2) + (a.x / a.z) * FOV
    sy1 = (SCREEN_H / 2) - (a.y / a.z) * FOV
    sx2 = (SCREEN_W / 2) + (b.x / b.z) * FOV
    sy2 = (SCREEN_H / 2) - (b.y / b.z) * FOV
    DrawVectorLine sx1, sy1, sx2, sy2, bright
END SUB



SUB DrawBullets
    DIM i AS INTEGER, dx AS SINGLE, dz AS SINGLE
    DIM cosCam AS SINGLE, sinCam AS SINGLE
    DIM headCam AS Vec3, tailCam AS Vec3
    DIM sx1 AS SINGLE, sy1 AS SINGLE, sx2 AS SINGLE, sy2 AS SINGLE
    DIM flareSize AS SINGLE
    DIM coreCol AS _UNSIGNED LONG, glowCol AS _UNSIGNED LONG

    cosCam = COS(PlayerAngle): sinCam = SIN(PlayerAngle)

    FOR i = 1 TO 10
        IF Bullets(i).active THEN
            ' 1. Transform Shell Nose (Head) into Camera Space
            dx = Bullets(i).x - PlayerX
            dz = Bullets(i).z - PlayerZ
            headCam.x = dx * cosCam - dz * sinCam
            headCam.y = Bullets(i).y - 2.2
            headCam.z = dx * sinCam + dz * cosCam

            ' 2. Transform Shell Tail (2.8 frames behind velocity) into Camera Space
            dx = (Bullets(i).x - Bullets(i).vx * 2.8) - PlayerX
            dz = (Bullets(i).z - Bullets(i).vz * 2.8) - PlayerZ
            tailCam.x = dx * cosCam - dz * sinCam
            tailCam.y = Bullets(i).y - 2.2
            tailCam.z = dx * sinCam + dz * cosCam

            IF headCam.z > NEAR_CLIP AND tailCam.z > NEAR_CLIP THEN
                sx1 = (SCREEN_W / 2) + (headCam.x / headCam.z) * FOV
                sy1 = (SCREEN_H / 2) - (headCam.y / headCam.z) * FOV
                sx2 = (SCREEN_W / 2) + (tailCam.x / tailCam.z) * FOV
                sy2 = (SCREEN_H / 2) - (tailCam.y / tailCam.z) * FOV

                ' Color-code Enemy (Hot Amber/Red) vs Player (Bright White-Green)
                IF Bullets(i).isEnemy THEN
                    coreCol = _RGB32(255, 230, 90)
                    glowCol = _RGB32(255, 70, 40)
                ELSE
                    coreCol = _RGB32(230, 255, 230)
                    glowCol = _RGB32(0, 255, 90)
                END IF

                ' Draw glowing tracer streak from tail to nose
                LINE (sx2, sy2)-(sx1, sy1), glowCol
                LINE (sx2, sy2 - 1)-(sx1, sy1 - 1), coreCol

                ' Draw 3D wireframe diamond flare at the nose (minimum 3px so distant shots stay visible)
                flareSize = 95 / headCam.z
                IF flareSize < 3.5 THEN flareSize = 3.5
                IF flareSize > 28 THEN flareSize = 28

                LINE (sx1 - flareSize, sy1)-(sx1, sy1 - flareSize), glowCol
                LINE (sx1, sy1 - flareSize)-(sx1 + flareSize, sy1), glowCol
                LINE (sx1 + flareSize, sy1)-(sx1, sy1 + flareSize), glowCol
                LINE (sx1, sy1 + flareSize)-(sx1 - flareSize, sy1), glowCol

                ' Bright hot center cross
                LINE (sx1 - flareSize * 0.5, sy1)-(sx1 + flareSize * 0.5, sy1), coreCol
                LINE (sx1, sy1 - flareSize * 0.5)-(sx1, sy1 + flareSize * 0.5), coreCol
            END IF
        END IF
    NEXT i
END SUB


' Phosphor Glow Vector Line
SUB DrawVectorLine (x1 AS SINGLE, y1 AS SINGLE, x2 AS SINGLE, y2 AS SINGLE, bright AS INTEGER)
    LINE (x1, y1)-(x2, y2), _RGBA32(0, 200, 0, 70)
    IF bright THEN
        LINE (x1, y1)-(x2, y2), _RGB32(160, 255, 160)
    ELSE
        LINE (x1, y1)-(x2, y2), _RGB32(0, 235, 0)
    END IF
END SUB
' =========================================================================
' HUD & RADAR
' =========================================================================

SUB DrawHUD
    DIM cx AS INTEGER, cy AS INTEGER
    DIM rx AS SINGLE, rz AS SINGLE, dx AS SINGLE, dz AS SINGLE
    DIM cosCam AS SINGLE, sinCam AS SINGLE

    cx = SCREEN_W \ 2
    cy = SCREEN_H \ 2

    ' --- Center Gun Sight ---
    LINE (cx - 35, cy - 20)-(cx - 15, cy - 20), _RGB32(0, 255, 0)
    LINE (cx + 15, cy - 20)-(cx + 35, cy - 20), _RGB32(0, 255, 0)
    LINE (cx - 35, cy + 20)-(cx - 15, cy + 20), _RGB32(0, 255, 0)
    LINE (cx + 15, cy + 20)-(cx + 35, cy + 20), _RGB32(0, 255, 0)
    LINE (cx, cy - 35)-(cx, cy - 12), _RGB32(0, 255, 0)
    LINE (cx, cy + 12)-(cx, cy + 35), _RGB32(0, 255, 0)

    ' --- Top-Center Radar Scanner with Sweeping Line ---
    DIM radX AS INTEGER, radY AS INTEGER, radR AS INTEGER
    STATIC SweepAngle AS SINGLE
    radX = cx: radY = 75: radR = 55

    CIRCLE (radX, radY), radR, _RGB32(0, 220, 0)
    ' 90-degree forward FOV cone lines
    LINE (radX, radY)-(radX - 38, radY - 38), _RGB32(0, 110, 0)
    LINE (radX, radY)-(radX + 38, radY - 38), _RGB32(0, 110, 0)

    ' Advance sweep angle (1 full rotation every 2 seconds at 60 FPS)
    SweepAngle = SweepAngle + (PI * 2) / 120
    IF SweepAngle >= PI * 2 THEN
        SweepAngle = SweepAngle - PI * 2
        _SNDPLAYCOPY SndPing ' Ping each time the sweep crosses straight ahead (0 rad)
    END IF

    ' Draw subtle fading phosphor trail behind the sweep beam
    DIM trailStep AS INTEGER, trailAng AS SINGLE, alphaVal AS INTEGER
    FOR trailStep = 1 TO 6
        trailAng = SweepAngle - (trailStep * 0.09)
        alphaVal = 140 - (trailStep * 20)
        LINE (radX, radY)-(radX + SIN(trailAng) * (radR - 2), radY - COS(trailAng) * (radR - 2)), _RGBA32(0, 255, 0, alphaVal)
    NEXT trailStep

    ' Draw primary bright sweep line
    LINE (radX, radY)-(radX + SIN(SweepAngle) * (radR - 2), radY - COS(SweepAngle) * (radR - 2)), _RGB32(140, 255, 140)

    ' --- Plot Active Enemies on Radar (Tank = Red, Supertank = Magenta, Missile = Yellow, UFO = Cyan) ---
    cosCam = COS(PlayerAngle): sinCam = SIN(PlayerAngle)
    DIM rIdx AS INTEGER, blipCol AS _UNSIGNED LONG
    FOR rIdx = 21 TO 23
        IF Objects(rIdx).active THEN
            dx = Objects(rIdx).x - PlayerX
            dz = Objects(rIdx).z - PlayerZ
            rx = (dx * cosCam - dz * sinCam) * 0.4
            rz = (dx * sinCam + dz * cosCam) * 0.4
            IF SQR(rx * rx + rz * rz) < radR - 4 THEN
                IF rIdx = 21 THEN
                    IF Objects(21).objType = 6 THEN
                        blipCol = _RGB32(255, 100, 255)
                    ELSE
                        blipCol = _RGB32(255, 60, 60)
                    END IF
                END IF
                IF rIdx = 22 THEN blipCol = _RGB32(255, 255, 60)
                IF rIdx = 23 THEN blipCol = _RGB32(60, 255, 255)
                CIRCLE (radX + rx, radY - rz), 3, blipCol
            END IF
        END IF
    NEXT rIdx

    ' --- Plot Active Enemy Shells on Radar ---
    DIM bRadIdx AS INTEGER
    FOR bRadIdx = 1 TO 10
        IF Bullets(bRadIdx).active AND Bullets(bRadIdx).isEnemy THEN
            dx = Bullets(bRadIdx).x - PlayerX
            dz = Bullets(bRadIdx).z - PlayerZ
            rx = (dx * cosCam - dz * sinCam) * 0.4
            rz = (dx * sinCam + dz * cosCam) * 0.4
            IF SQR(rx * rx + rz * rz) < radR - 4 THEN
                PSET (radX + rx, radY - rz), _RGB32(255, 160, 40)
                CIRCLE (radX + rx, radY - rz), 1.5, _RGB32(255, 80, 40)
            END IF
        END IF
    NEXT bRadIdx


    ' --- Score, Controls & Status Alerts ---
    COLOR _RGB32(0, 255, 0)
    _PRINTSTRING (SCREEN_W - 200, 30), "SCORE:" + STR$(Score)
    _PRINTSTRING (20, 30), "WASD/ARROWS: DRIVE  SPACE: FIRE"

    IF MotionBlocked THEN
        COLOR _RGB32(255, 60, 60)
        _PRINTSTRING (cx - 60, cy + 60), "MOTION BLOCKED"
    END IF

    IF Objects(22).active THEN
        COLOR _RGB32(255, 220, 40)
        _PRINTSTRING (cx - 65, 140), "GUIDED MISSILE!"
    END IF

    IF BonusBannerTimer > 0 THEN
        BonusBannerTimer = BonusBannerTimer - 1
        IF (BonusBannerTimer MOD 16) < 10 THEN
            COLOR _RGB32(120, 255, 120)
            _PRINTSTRING (cx - 50, 165), "BONUS TANK!"
        END IF
    END IF

    ' --- Draw Reserve Tank Icons (Up to 5 Lives) ---
    DIM lifeIdx AS INTEGER, lx AS INTEGER, ly AS INTEGER
    FOR lifeIdx = 1 TO PlayerLives
        lx = SCREEN_W - 235 + (lifeIdx * 38)
        ly = 65
        ' Mini wireframe tank icon
        LINE (lx, ly)-(lx + 26, ly), _RGB32(0, 235, 0)
        LINE (lx + 26, ly)-(lx + 22, ly - 7), _RGB32(0, 235, 0)
        LINE (lx + 22, ly - 7)-(lx + 4, ly - 7), _RGB32(0, 235, 0)
        LINE (lx + 4, ly - 7)-(lx, ly), _RGB32(0, 235, 0)
        LINE (lx + 8, ly - 7)-(lx + 10, ly - 12), _RGB32(0, 235, 0)
        LINE (lx + 10, ly - 12)-(lx + 18, ly - 12), _RGB32(0, 235, 0)
        LINE (lx + 18, ly - 12)-(lx + 20, ly - 7), _RGB32(0, 235, 0)
        LINE (lx + 20, ly - 10)-(lx + 30, ly - 10), _RGB32(0, 235, 0)
    NEXT lifeIdx

    ' --- Cracked Windshield Overlay (When Hit) ---
    IF HitTimer > 0 THEN
        DrawCrackedGlass cx, cy
    END IF
END SUB


' =========================================================================
' PROCEDURAL ARCADE AUDIO (POKEY-STYLE SYNTHESIS)
' =========================================================================
SUB InitSounds
    DIM rate AS LONG
    rate = _SNDRATE

    ' 1A. Idle Engine Rumble (42 Hz & 46 Hz)
    SndEngine = _SNDNEW(rate \ 2, 1, 16)
    DIM m AS _MEM, i AS LONG, samples AS LONG, s AS SINGLE, sampleInt AS INTEGER, t AS SINGLE
    m = _MEMSOUND(SndEngine)
    samples = rate \ 2
    FOR i = 0 TO samples - 1
        t = i / rate
        s = SGN(SIN(2 * PI * 42 * t)) * 0.25 + SGN(SIN(2 * PI * 46 * t)) * 0.25 + SIN(2 * PI * 84 * t) * 0.2
        sampleInt = INT(s * 12000)
        _MEMPUT m, m.OFFSET + i * 2, sampleInt AS INTEGER
    NEXT i
    _MEMFREE m
    _SNDVOL SndEngine, 0.25
    _SNDLOOP SndEngine

    ' 1B. Driving Engine Rumble (54 Hz & 58 Hz - pitched up ~25%)
    SndEngineDrive = _SNDNEW(rate \ 2, 1, 16)
    m = _MEMSOUND(SndEngineDrive)
    FOR i = 0 TO samples - 1
        t = i / rate
        s = SGN(SIN(2 * PI * 54 * t)) * 0.25 + SGN(SIN(2 * PI * 58 * t)) * 0.25 + SIN(2 * PI * 108 * t) * 0.2
        sampleInt = INT(s * 12000)
        _MEMPUT m, m.OFFSET + i * 2, sampleInt AS INTEGER
    NEXT i
    _MEMFREE m
    _SNDVOL SndEngineDrive, 0.0
    _SNDLOOP SndEngineDrive


    ' 2. Radar Ping (0.12 sec crisp 1200Hz pulse with decay)
    SndPing = _SNDNEW(INT(rate * 0.12), 1, 16)
    m = _MEMSOUND(SndPing)
    samples = INT(rate * 0.12)
    FOR i = 0 TO samples - 1
        t = i / rate
        DIM env AS SINGLE
        env = 1.0 - (i / samples)
        s = SIN(2 * PI * 1180 * t) * env
        sampleInt = INT(s * 14000)
        _MEMPUT m, m.OFFSET + i * 2, sampleInt AS INTEGER
    NEXT i
    _MEMFREE m
    _SNDVOL SndPing, 0.25

    ' 3. Cannon Blast (0.45 sec frequency drop + white noise punch)
    SndFire = _SNDNEW(INT(rate * 0.45), 1, 16)
    m = _MEMSOUND(SndFire)
    samples = INT(rate * 0.45)
    DIM phase AS SINGLE, freq AS SINGLE
    phase = 0
    FOR i = 0 TO samples - 1
        env = (1.0 - (i / samples)) ^ 1.5
        freq = 320 * ((1.0 - (i / samples)) ^ 2) + 45
        phase = phase + (2 * PI * freq) / rate
        DIM noise AS SINGLE
        noise = (RND * 2 - 1) * (1.0 - (i / samples))
        s = (SGN(SIN(phase)) * 0.5 + noise * 0.7) * env
        IF s > 1 THEN
            s = 1
        ELSEIF s < -1 THEN
            s = -1
        END IF

        sampleInt = INT(s * 24000)
        _MEMPUT m, m.OFFSET + i * 2, sampleInt AS INTEGER
    NEXT i
    _MEMFREE m
    _SNDVOL SndFire, 0.6

    ' 4. Explosion (1.1 sec low-pass filtered noise)
    SndBoom = _SNDNEW(INT(rate * 1.1), 1, 16)
    m = _MEMSOUND(SndBoom)
    samples = INT(rate * 1.1)
    DIM lp AS SINGLE
    lp = 0
    FOR i = 0 TO samples - 1
        env = (1.0 - (i / samples)) ^ 1.8
        noise = RND * 2 - 1
        ' Simple low-pass filter for deep bass boom
        lp = lp + 0.08 * (noise - lp)
        s = lp * 3.5 * env
        IF s > 1 THEN
            s = 1
        ELSEIF s < -1 THEN
            s = -1
        END IF
        sampleInt = INT(s * 28000)
        _MEMPUT m, m.OFFSET + i * 2, sampleInt AS INTEGER
    NEXT i
    _MEMFREE m
    _SNDVOL SndBoom, 0.85

    ' 5. UFO Warble (0.4 sec frequency-modulated sci-fi tone)
    SndUFO = _SNDNEW(INT(rate * 0.4), 1, 16)
    m = _MEMSOUND(SndUFO)
    samples = INT(rate * 0.4)
    phase = 0
    FOR i = 0 TO samples - 1
        t = i / rate
        freq = 580 + SIN(2 * PI * 12 * t) * 140
        phase = phase + (2 * PI * freq) / rate
        s = SIN(phase) * 0.4
        sampleInt = INT(s * 14000)
        _MEMPUT m, m.OFFSET + i * 2, sampleInt AS INTEGER
    NEXT i
    _MEMFREE m
    _SNDVOL SndUFO, 0.35

    ' 6. Guided Missile Warning Siren (0.35 sec high-low arcade alarm)
    SndAlert = _SNDNEW(INT(rate * 0.35), 1, 16)
    m = _MEMSOUND(SndAlert)
    samples = INT(rate * 0.35)
    phase = 0
    FOR i = 0 TO samples - 1
        t = i / rate
        IF t < 0.175 THEN freq = 980 ELSE freq = 740
        phase = phase + (2 * PI * freq) / rate
        s = SGN(SIN(phase)) * 0.35
        sampleInt = INT(s * 14000)
        _MEMPUT m, m.OFFSET + i * 2, sampleInt AS INTEGER
    NEXT i
    _MEMFREE m
    _SNDVOL SndAlert, 0.45


    ' 7. Extra Life Chime (0.55 sec 4-note rising Atari fanfare)
    SndExtraLife = _SNDNEW(INT(rate * 0.55), 1, 16)
    m = _MEMSOUND(SndExtraLife)
    samples = INT(rate * 0.55)
    phase = 0
    DIM noteTime AS SINGLE
    FOR i = 0 TO samples - 1
        t = i / rate
        IF t < 0.12 THEN
            freq = 523.25 ' C5
        ELSEIF t < 0.24 THEN
            freq = 659.25 ' E5
        ELSEIF t < 0.36 THEN
            freq = 783.99 ' G5
        ELSE
            freq = 1046.50 ' C6
        END IF
        phase = phase + (2 * PI * freq) / rate
        noteTime = t - INT(t / 0.12) * 0.12
        env = 1.0 - (noteTime * 3.5)
        IF env < 0.2 THEN env = 0.2
        s = SGN(SIN(phase)) * 0.35 * env
        sampleInt = INT(s * 15000)
        _MEMPUT m, m.OFFSET + i * 2, sampleInt AS INTEGER
    NEXT i
    _MEMFREE m
    _SNDVOL SndExtraLife, 0.55

    ' 8. Shell Ricochet / Obstacle Impact (0.18 sec crisp metallic zip)
    SndRicochet = _SNDNEW(INT(rate * 0.18), 1, 16)
    m = _MEMSOUND(SndRicochet)
    samples = INT(rate * 0.18)
    phase = 0
    FOR i = 0 TO samples - 1
        t = i / rate
        env = (1.0 - (i / samples)) ^ 2
        freq = 1400 - (i / samples) * 850 + SIN(2 * PI * 45 * t) * 180
        phase = phase + (2 * PI * freq) / rate
        s = SGN(SIN(phase)) * 0.35 * env
        sampleInt = INT(s * 14000)
        _MEMPUT m, m.OFFSET + i * 2, sampleInt AS INTEGER
    NEXT i
    _MEMFREE m
    _SNDVOL SndRicochet, 0.35

END SUB

' =========================================================================
' 3D WIREFRAME EXPLOSION DEBRIS
' =========================================================================
SUB SpawnExplosion (wx AS SINGLE, wz AS SINGLE)
    DIM i AS INTEGER, spawned AS INTEGER
    spawned = 0
    FOR i = 1 TO 40
        IF NOT Debris(i).active THEN
            Debris(i).active = -1
            Debris(i).x = wx + (RND - 0.5) * 2
            Debris(i).y = 1.0 + RND * 2.0
            Debris(i).z = wz + (RND - 0.5) * 2

            ' Outward burst velocity + upward arc
            DIM dirAngle AS SINGLE, speed AS SINGLE
            dirAngle = RND * PI * 2
            speed = 0.25 + RND * 0.55
            Debris(i).vx = SIN(dirAngle) * speed
            Debris(i).vy = 0.25 + RND * 0.45
            Debris(i).vz = COS(dirAngle) * speed

            Debris(i).angle = RND * PI * 2
            Debris(i).vAngle = (RND - 0.5) * 0.25
            Debris(i).size = 0.8 + RND * 1.4
            Debris(i).maxLife = 45 + INT(RND * 35)
            Debris(i).life = Debris(i).maxLife

            spawned = spawned + 1
            IF spawned >= 18 THEN EXIT SUB ' Spawn 18 tumbling shards per tank
        END IF
    NEXT i
END SUB

SUB UpdateDebris
    DIM i AS INTEGER
    FOR i = 1 TO 40
        IF Debris(i).active THEN
            Debris(i).x = Debris(i).x + Debris(i).vx
            Debris(i).y = Debris(i).y + Debris(i).vy
            Debris(i).z = Debris(i).z + Debris(i).vz

            ' Gravity pull & ground bounce
            Debris(i).vy = Debris(i).vy - 0.018
            IF Debris(i).y < 0.2 THEN
                Debris(i).y = 0.2
                Debris(i).vy = -Debris(i).vy * 0.45
                Debris(i).vx = Debris(i).vx * 0.75
                Debris(i).vz = Debris(i).vz * 0.75
            END IF

            Debris(i).angle = Debris(i).angle + Debris(i).vAngle
            Debris(i).life = Debris(i).life - 1
            IF Debris(i).life <= 0 THEN Debris(i).active = 0
        END IF
    NEXT i
END SUB

SUB DrawDebris
    DIM i AS INTEGER, k AS INTEGER
    DIM cosCam AS SINGLE, sinCam AS SINGLE
    DIM localP(1 TO 3) AS Vec3, camP(1 TO 3) AS Vec3
    DIM wx AS SINGLE, wz AS SINGLE, dx AS SINGLE, dz AS SINGLE
    DIM s AS SINGLE, cA AS SINGLE, sA AS SINGLE

    cosCam = COS(PlayerAngle): sinCam = SIN(PlayerAngle)

    FOR i = 1 TO 40
        IF Debris(i).active THEN
            s = Debris(i).size
            cA = COS(Debris(i).angle): sA = SIN(Debris(i).angle)

            ' Define a 3D tumbling triangular/V-shaped shard
            localP(1).x = -s: localP(1).y = -s * 0.5: localP(1).z = 0
            localP(2).x = s: localP(2).y = 0: localP(2).z = s * 0.5
            localP(3).x = 0: localP(3).y = s: localP(3).z = -s * 0.5

            ' Transform each vertex into camera space
            FOR k = 1 TO 3
                wx = localP(k).x * cA + localP(k).z * sA + Debris(i).x
                wz = -localP(k).x * sA + localP(k).z * cA + Debris(i).z

                dx = wx - PlayerX
                dz = wz - PlayerZ

                camP(k).x = dx * cosCam - dz * sinCam
                camP(k).y = (localP(k).y + Debris(i).y) - 2.2
                camP(k).z = dx * sinCam + dz * cosCam
            NEXT k

            ' Draw V-shard (2 edges) or full triangle (every 3rd piece)
            ProjectAndDraw3DLine camP(1), camP(2), -1
            ProjectAndDraw3DLine camP(2), camP(3), -1
            IF (i MOD 3) = 0 THEN ProjectAndDraw3DLine camP(3), camP(1), -1
        END IF
    NEXT i
END SUB

SUB DrawCrackedGlass (cx AS INTEGER, cy AS INTEGER)
    DIM redCol AS _UNSIGNED LONG, brightRed AS _UNSIGNED LONG
    redCol = _RGB32(220, 40, 40)
    brightRed = _RGB32(255, 110, 110)

    ' Screen flash on initial impact
    IF HitTimer > 88 THEN
        LINE (0, 0)-(SCREEN_W, SCREEN_H), _RGBA32(255, 50, 50, 110), BF
    END IF

    ' Jagged radial fractures from viewport center
    LINE (cx, cy)-(cx - 90, cy - 60), brightRed
    LINE (cx - 90, cy - 60)-(cx - 240, cy - 110), redCol
    LINE (cx - 240, cy - 110)-(cx - 420, cy - 260), redCol
    LINE (cx - 90, cy - 60)-(cx - 140, cy - 210), redCol

    LINE (cx, cy)-(cx + 75, cy - 85), brightRed
    LINE (cx + 75, cy - 85)-(cx + 210, cy - 150), redCol
    LINE (cx + 210, cy - 150)-(cx + 450, cy - 290), redCol
    LINE (cx + 210, cy - 150)-(cx + 310, cy - 40), redCol

    LINE (cx, cy)-(cx - 65, cy + 80), brightRed
    LINE (cx - 65, cy + 80)-(cx - 190, cy + 170), redCol
    LINE (cx - 190, cy + 170)-(cx - 390, cy + 310), redCol
    LINE (cx - 65, cy + 80)-(cx + 20, cy + 230), redCol

    LINE (cx, cy)-(cx + 110, cy + 55), brightRed
    LINE (cx + 110, cy + 55)-(cx + 260, cy + 140), redCol
    LINE (cx + 260, cy + 140)-(cx + 460, cy + 280), redCol
    LINE (cx + 110, cy + 55)-(cx + 180, cy + 240), redCol

    ' Cross-fracture spiderweb segments
    LINE (cx - 90, cy - 60)-(cx + 75, cy - 85), redCol
    LINE (cx + 75, cy - 85)-(cx + 110, cy + 55), redCol
    LINE (cx + 110, cy + 55)-(cx - 65, cy + 80), redCol
    LINE (cx - 65, cy + 80)-(cx - 90, cy - 60), redCol
END SUB

FUNCTION HasLineOfSight% (x1 AS SINGLE, z1 AS SINGLE, x2 AS SINGLE, z2 AS SINGLE)
    DIM segX AS SINGLE, segZ AS SINGLE, segLenSq AS SINGLE
    DIM i AS INTEGER, toObsX AS SINGLE, toObsZ AS SINGLE
    DIM t AS SINGLE, closestX AS SINGLE, closestZ AS SINGLE
    DIM distSq AS SINGLE, rad AS SINGLE

    segX = x2 - x1
    segZ = z2 - z1
    segLenSq = segX * segX + segZ * segZ
    IF segLenSq < 0.01 THEN
        HasLineOfSight% = -1
        EXIT FUNCTION
    END IF

    FOR i = 1 TO 20
        IF Objects(i).active THEN
            toObsX = Objects(i).x - x1
            toObsZ = Objects(i).z - z1
            t = (toObsX * segX + toObsZ * segZ) / segLenSq

            ' Check only obstacles situated between the enemy and the player
            IF t > 0.0 AND t < 1.0 THEN
                closestX = x1 + t * segX
                closestZ = z1 + t * segZ
                distSq = (Objects(i).x - closestX) ^ 2 + (Objects(i).z - closestZ) ^ 2
                rad = Objects(i).radius + 0.8
                IF distSq < (rad * rad) THEN
                    HasLineOfSight% = 0
                    EXIT FUNCTION
                END IF
            END IF
        END IF
    NEXT i

    HasLineOfSight% = -1
END FUNCTION

' =========================================================================
' ATTRACT MODE & HIGH SCORE PERSISTENCE
' =========================================================================
SUB LoadHighScores
    DIM i AS INTEGER
    IF _FILEEXISTS("battlezone_hi.dat") THEN
        OPEN "battlezone_hi.dat" FOR INPUT AS #1
        FOR i = 1 TO 5
            IF NOT EOF(1) THEN
                INPUT #1, HighScores(i).initials, HighScores(i).pts
            END IF
        NEXT i
        CLOSE #1
    ELSE
        ' Default arcade leaderboard
        HighScores(1).initials = "MAX": HighScores(1).pts = 15000
        HighScores(2).initials = "ACE": HighScores(2).pts = 10000
        HighScores(3).initials = "REX": HighScores(3).pts = 7000
        HighScores(4).initials = "JET": HighScores(4).pts = 4000
        HighScores(5).initials = "ZAP": HighScores(5).pts = 2000
        SaveHighScores
    END IF
END SUB

SUB SaveHighScores
    DIM i AS INTEGER
    OPEN "battlezone_hi.dat" FOR OUTPUT AS #1
    FOR i = 1 TO 5
        PRINT #1, HighScores(i).initials; ","; HighScores(i).pts
    NEXT i
    CLOSE #1
END SUB

SUB CheckHighScore
    DIM i AS INTEGER, j AS INTEGER
    NewHighIndex = 0
    FOR i = 1 TO 5
        IF Score > HighScores(i).pts THEN
            ' Shift lower scores down
            FOR j = 5 TO i + 1 STEP -1
                HighScores(j) = HighScores(j - 1)
            NEXT j
            HighScores(i).initials = "AAA"
            HighScores(i).pts = Score
            NewHighIndex = i
            EntryCharPos = 1
            EXIT FOR
        END IF
    NEXT i
END SUB

SUB DrawTitleScreen
    STATIC BlinkTimer AS INTEGER
    DIM cx AS INTEGER, i AS INTEGER
    cx = SCREEN_W \ 2
    BlinkTimer = (BlinkTimer + 1) MOD 60

    ' Bold Retro Vector Banner
    COLOR _RGB32(0, 255, 0)
    _PRINTSTRING (cx - 115, 70), "B  A  T  T  L  E  Z  O  N  E"
    COLOR _RGB32(0, 190, 0)
    _PRINTSTRING (cx - 92, 95), "QB64-PE VECTOR EDITION"

    ' Top 5 High Score Table
    COLOR _RGB32(160, 255, 160)
    _PRINTSTRING (cx - 65, 155), "--- HIGH SCORES ---"
    FOR i = 1 TO 5
        DIM rowStr AS STRING
        rowStr = STR$(i) + ".  " + HighScores(i).initials + "  " + STR$(HighScores(i).pts)
        _PRINTSTRING (cx - 75, 180 + i * 24), rowStr
    NEXT i

    ' Blinking Start Prompt
    IF BlinkTimer < 40 THEN
        COLOR _RGB32(0, 255, 0)
        _PRINTSTRING (cx - 110, SCREEN_H - 95), "PRESS SPACE OR ENTER TO START"
    END IF
    COLOR _RGB32(0, 170, 0)
    _PRINTSTRING (cx - 135, SCREEN_H - 65), "WASD/ARROWS: DRIVE  SPACE: FIRE  ESC: QUIT"
END SUB

SUB DrawGameOverOverlay
    DIM cx AS INTEGER, cy AS INTEGER
    cx = SCREEN_W \ 2: cy = SCREEN_H \ 2

    COLOR _RGB32(255, 60, 60)
    _PRINTSTRING (cx - 45, cy - 85), "GAME OVER"

    IF NewHighIndex > 0 THEN

        ' Handle 3-Letter Initial Entry
        COLOR _RGB32(255, 255, 80)
        _PRINTSTRING (cx - 115, cy - 55), "NEW HIGH SCORE! ENTER INITIALS:"

        DIM k AS STRING
        k = UCASE$(INKEY$)
        IF LEN(k) = 1 THEN
            IF k >= "A" AND k <= "Z" THEN
                MID$(HighScores(NewHighIndex).initials, EntryCharPos, 1) = k
                EntryCharPos = EntryCharPos + 1
            ELSEIF k = CHR$(8) AND EntryCharPos > 1 THEN ' Backspace
                EntryCharPos = EntryCharPos - 1
            END IF
        END IF

        IF EntryCharPos > 3 THEN
            SaveHighScores
            NewHighIndex = 0
            InitWorld
            GameState = 0
        ELSE
            COLOR _RGB32(0, 255, 0)
            _PRINTSTRING (cx - 20, cy - 25), HighScores(NewHighIndex).initials
        END IF

    ELSE
        ' Clear key buffer & wait for R (Restart) or T (Title Screen)
        DIM dummy AS STRING: dummy = INKEY$
        COLOR _RGB32(0, 255, 0)
        _PRINTSTRING (cx - 115, cy - 45), "PRESS 'R' TO PLAY AGAIN"
        _PRINTSTRING (cx - 115, cy - 20), "PRESS 'T' FOR TITLE SCREEN"

        IF _KEYDOWN(114) OR _KEYDOWN(82) THEN
            InitWorld
            GameState = 1
        ELSEIF _KEYDOWN(116) OR _KEYDOWN(84) THEN
            InitWorld
            GameState = 0
        END IF
    END IF
END SUB

' =========================================================================
' 3D SHELL IMPACT SPARKS
' =========================================================================
SUB SpawnSparks (wx AS SINGLE, wz AS SINGLE)
    DIM i AS INTEGER, spawned AS INTEGER
    spawned = 0
    FOR i = 1 TO 40
        IF NOT Sparks(i).active THEN
            Sparks(i).active = -1
            Sparks(i).x = wx
            Sparks(i).y = 2.0 + (RND - 0.5) * 0.6
            Sparks(i).z = wz

            DIM dirAngle AS SINGLE, speed AS SINGLE
            dirAngle = RND * PI * 2
            speed = 0.35 + RND * 0.65
            Sparks(i).vx = SIN(dirAngle) * speed
            Sparks(i).vy = 0.12 + RND * 0.35
            Sparks(i).vz = COS(dirAngle) * speed
            Sparks(i).life = 14 + INT(RND * 10) ' Short, snappy 0.25s burst

            spawned = spawned + 1
            IF spawned >= 10 THEN EXIT SUB ' 10 glowing streaks per impact
        END IF
    NEXT i
END SUB

SUB UpdateSparks
    DIM i AS INTEGER
    FOR i = 1 TO 40
        IF Sparks(i).active THEN
            Sparks(i).x = Sparks(i).x + Sparks(i).vx
            Sparks(i).y = Sparks(i).y + Sparks(i).vy
            Sparks(i).z = Sparks(i).z + Sparks(i).vz

            Sparks(i).vy = Sparks(i).vy - 0.025 ' Light gravity
            IF Sparks(i).y < 0.1 THEN Sparks(i).y = 0.1

            Sparks(i).life = Sparks(i).life - 1
            IF Sparks(i).life <= 0 THEN Sparks(i).active = 0
        END IF
    NEXT i
END SUB

SUB DrawSparks
    DIM i AS INTEGER
    DIM cosCam AS SINGLE, sinCam AS SINGLE
    DIM p1 AS Vec3, p2 AS Vec3
    DIM dx AS SINGLE, dz AS SINGLE

    cosCam = COS(PlayerAngle): sinCam = SIN(PlayerAngle)

    FOR i = 1 TO 40
        IF Sparks(i).active THEN
            ' Head of spark streak in camera space
            dx = Sparks(i).x - PlayerX
            dz = Sparks(i).z - PlayerZ
            p1.x = dx * cosCam - dz * sinCam
            p1.y = Sparks(i).y - 2.2
            p1.z = dx * sinCam + dz * cosCam

            ' Tail of spark streak (trailing slightly behind velocity vector)
            dx = (Sparks(i).x - Sparks(i).vx * 1.6) - PlayerX
            dz = (Sparks(i).z - Sparks(i).vz * 1.6) - PlayerZ
            p2.x = dx * cosCam - dz * sinCam
            p2.y = (Sparks(i).y - Sparks(i).vy * 1.6) - 2.2
            p2.z = dx * sinCam + dz * cosCam

            ProjectAndDraw3DLine p1, p2, -1
        END IF
    NEXT i
END SUB

' =========================================================================
' 3D PERSPECTIVE GROUND GRID (Extends to Horizon)
' =========================================================================
SUB DrawGroundGrid
    CONST GRID_STEP = 30.0 ' World units between grid lines
    CONST GRID_RADIUS = 480.0 ' Extends all the way to the mountain base

    DIM startX AS SINGLE, startZ AS SINGLE
    DIM gx AS SINGLE, gz AS SINGLE
    DIM cosCam AS SINGLE, sinCam AS SINGLE
    DIM p1 AS Vec3, p2 AS Vec3, dx AS SINGLE, dz AS SINGLE

    ' Snap grid origin to the nearest multiple of GRID_STEP in world space
    startX = INT(PlayerX / GRID_STEP) * GRID_STEP
    startZ = INT(PlayerZ / GRID_STEP) * GRID_STEP

    cosCam = COS(PlayerAngle)
    sinCam = SIN(PlayerAngle)

    ' 1. Draw North-South Grid Lines (running parallel to Z axis)
    FOR gx = startX - GRID_RADIUS TO startX + GRID_RADIUS STEP GRID_STEP
        FOR gz = startZ - GRID_RADIUS TO startZ + GRID_RADIUS - 60 STEP 60
            dx = gx - PlayerX
            dz = gz - PlayerZ
            p1.x = dx * cosCam - dz * sinCam
            p1.y = -2.2
            p1.z = dx * sinCam + dz * cosCam

            dz = (gz + 60) - PlayerZ
            p2.x = dx * cosCam - dz * sinCam
            p2.y = -2.2
            p2.z = dx * sinCam + dz * cosCam

            ProjectAndDrawGridLine p1, p2
        NEXT gz
    NEXT gx

    ' 2. Draw East-West Grid Lines (running parallel to X axis)
    FOR gz = startZ - GRID_RADIUS TO startZ + GRID_RADIUS STEP GRID_STEP
        FOR gx = startX - GRID_RADIUS TO startX + GRID_RADIUS - 60 STEP 60
            dx = gx - PlayerX
            dz = gz - PlayerZ
            p1.x = dx * cosCam - dz * sinCam
            p1.y = -2.2
            p1.z = dx * sinCam + dz * cosCam

            dx = (gx + 60) - PlayerX
            p2.x = dx * cosCam - dz * sinCam
            p2.y = -2.2
            p2.z = dx * sinCam + dz * cosCam

            ProjectAndDrawGridLine p1, p2
        NEXT gx
    NEXT gz
END SUB

SUB ProjectAndDrawGridLine (p1 AS Vec3, p2 AS Vec3)
    DIM a AS Vec3, b AS Vec3, t AS SINGLE
    a = p1: b = p2

    ' Cull if behind camera
    IF a.z < NEAR_CLIP AND b.z < NEAR_CLIP THEN EXIT SUB

    ' Near-plane clipping
    IF a.z < NEAR_CLIP THEN
        t = (NEAR_CLIP - a.z) / (b.z - a.z)
        a.x = a.x + t * (b.x - a.x)
        a.y = a.y + t * (b.y - a.y)
        a.z = NEAR_CLIP
    ELSEIF b.z < NEAR_CLIP THEN
        t = (NEAR_CLIP - b.z) / (a.z - b.z)
        b.x = b.x + t * (a.x - b.x)
        b.y = b.y + t * (a.y - b.y)
        b.z = NEAR_CLIP
    END IF

    ' Project to 2D screen
    DIM sx1 AS SINGLE, sy1 AS SINGLE, sx2 AS SINGLE, sy2 AS SINGLE
    sx1 = (SCREEN_W / 2) + (a.x / a.z) * FOV
    sy1 = (SCREEN_H / 2) - (a.y / a.z) * FOV
    sx2 = (SCREEN_W / 2) + (b.x / b.z) * FOV
    sy2 = (SCREEN_H / 2) - (b.y / b.z) * FOV

    ' Smoothly fade brightness toward the horizon (z = 480) to eliminate horizon banding
    DIM avgZ AS SINGLE, greenVal AS INTEGER
    avgZ = (a.z + b.z) * 0.5
    greenVal = INT(85 * (1.0 - (avgZ / 480.0)))
    IF greenVal < 12 THEN greenVal = 12

    LINE (sx1, sy1)-(sx2, sy2), _RGB32(0, greenVal, 0)
END SUB
