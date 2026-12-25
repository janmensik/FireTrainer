# Technická architektura FireTrainer v2 (Roblox Studio + Rojo)

Tento dokument popisuje čistou, plně modulární architekturu verze 2 navrženou tak, aby **100 % zdrojového kódu a herní logiky žilo v repozitáři (`src/`)** pod správou **Rojo** (`default.project.json`), bez jakýchkoli skrytých skriptů uvnitř souboru `.rbxlx`.

---

## 1. Struktura repozitáře a `default.project.json`

Všechny soubory v `src/` používají konvenci Rojo (`*.server.luau`, `*.client.luau`, `*.luau` pro moduly) a přísné typování (`--!strict`):

```text
FireTrainer/
├── default.project.json          # Rojo mapování do ReplicatedStorage, ServerScriptService, StarterPlayerScripts
├── Instruction.md                # Metodické a herní zadání v2
├── znalostni_baze.md             # Rejstřík dokumentů BŘ (zdroje/)
├── docs/
│   ├── ARCHITECTURE.md           # Tento dokument
│   ├── MODEL_CONTRACT.md         # Kontrakt 3D modelů, tagů a atributů + procedurální fallback
│   └── IMPLEMENTATION_PLAN.md    # Fázovaný plán přestavby a akceptační testy
└── src/
    ├── shared/                   # ReplicatedStorage.Shared (sdíleno serverem i klientem)
    │   ├── Config.luau           # Veškeré fyzikální konstanty, prahy BŘ, texty upozornění
    │   ├── Types.luau            # Sdílené Luau typy (RoleId, BranchState, FireZone, ScenarioDef...)
    │   ├── WaterNetworkGraph.luau# Čistě funkční řešič tlaků, průtoků, ztrát a zásobování
    │   ├── RoleCatalog.luau      # Definice rolí 1+5 (VZ, S, H1..H4) a oprávnění
    │   ├── ScenarioCatalog.luau  # Seznam scénářů pro úvodní menu i server
    │   ├── Zones.luau            # Hráč v zakouřeném prostoru, přiváděcí a odváděcí otvory budovy
    │   ├── InstructorRules.luau  # Katalog pravidel BŘ (ML kódy, texty toastů, cooldowny)
    │   └── Net/
    │       └── Remotes.luau      # Jednotná definice a získání RemoteEvent / RemoteFunction
    ├── server/                   # ServerScriptService.Server
    │   ├── init.server.luau      # JEDINÝ serverový vstupní bod (nahrazuje skrytý RBX_ServerLoader)
    │   ├── Core/
    │   │   ├── RoleService.luau          # Dynamická správa rolí 1+5 a odemykání neobsazených funkcí
    │   │   ├── EquipmentService.luau     # Generátor Toolů, roletové skříně CAS, OOP/IDP výstroj
    │   │   ├── InstructorService.luau    # Detekce porušení BŘ, throttling toastů, deník událostí
    │   │   ├── ProceduralBuilder.luau    # Fallback stavitel CAS, aut, garáže a nástrojů (když chybí v Workspace)
    │   │   ├── ModelKit.luau             # Stavebnice detailních modelů z Partů (bez externích assetů)
    │   │   ├── VehicleParts.luau         # Kola a registrační značky
    │   │   ├── CasBuilder.luau           # Vzhled CAS 20
    │   │   ├── CarBuilder.luau           # Vzhled osobního auta
    │   │   ├── HouseBuilder.luau         # Dvoupodlažní rodinný dům pro scénář požáru domu
    │   │   └── FirefighterOutfit.luau    # Výstroj hasiče a tři stavy IDP
    │   ├── Simulation/
    │   │   ├── ScenarioService.luau      # Načítání/reset scénářů (Auto ICE/LPG/EV, Garáž, Dům), vítr, provoz
    │   │   ├── LobbyService.luau         # Úvodní menu: družstvo, volba scénáře, společné zahájení
    │   │   ├── HouseService.luau         # Požár domu: obhlídka, elektřina, plyn, vstup, plnění kroků
    │   │   ├── LadderService.luau        # Ustavení a odnesení nastavovacího žebříku
    │   │   ├── StagingService.luau       # Taktické ustavení CAS (bez VehicleSeat fyziky), klíny, majáky
    │   │   ├── HoseService.luau          # Správa portů (Socketů), rozdělovačů, Walk-and-Lay napojení
    │   │   ├── PumpService.luau          # Serverová smyčka WaterNetworkGraph, tlak, prasknutí hadic, hydrant
    │   │   ├── FireService.luau          # Multi-uzlový oheň, šíření, tepelná vrstva garáže, zpětné vzplanutí
    │   │   ├── NozzleServerService.luau  # Autorita míření (raycast+kužel+okluze), zásah ohně, zpětný ráz na serveru
    │   │   ├── HazardService.luau        # Sálavé teplo, dýchání bez IDP, elektřina EV, LPG BLEVE, AI provoz
    │   │   └── VentilationService.luau   # Přetlaková ventilace (PPV), proudění vzduchu, odvod kouře
    └── client/                   # StarterPlayer.StarterPlayerScripts.Client
        ├── init.client.luau      # JEDINÝ klientský vstupní bod (nahrazuje skrytý RBX_ClientLoader)
        ├── Controllers/
        │   ├── StartMenuController.luau  # Úvodní menu (tlačítko Menu ho otevře i během zásahu)
        │   ├── ObjectiveController.luau  # Přehled kroků zásahu u rodinného domu
        │   ├── RoleMenuController.luau   # Horní lišta: role 1+5, tlačítko menu
        │   ├── StagingController.luau    # Náhledové ustavení CAS (vzdálenost, úhel, směr větru)
        │   ├── HoseVisualController.luau # Klientem renderované lomené Beam segmenty hadic podle terénu
        │   ├── HoseCarryController.luau  # Náhled délky a napnutí při tažení hadice (Walk-and-Lay)
        │   ├── PumpPanelController.luau  # Okno panelu čerpadla: budíky, otočné ovladače, kola výtlaků, páka plynu
        │   ├── DistributorPanelController.luau # Okno rozdělovače: páka každého výstupu, klávesy J / K / L
        │   ├── NozzleController.luau     # HUD proudnice, míření kamerou, částice proudu, kamerový ráz
        │   ├── ThermalCameraController.luau # Reálný FLIR náhled přes ViewportFrame + bodový teploměr
        │   ├── ScbaController.luau       # HUD tlaku a stavu IDP, maska (M), zorník, akustický varovný signál, efekt kouře
        │   ├── HandToolController.luau   # Ovládání nářadí (Halligan na kapotu/dveře, kužely, PPV, klíny)
        │   ├── VehicleLightsController.luau # Blikání majáků a boční osvětlení CAS
        │   └── ToastController.luau      # Instruktorské toasty BŘ + Deník zásahu (Tab)
        └── UI/
            └── Theme.luau                # Jednotná paleta barev, typografie a UI komponenty
```

### Klíčová změna v `default.project.json`
`StarterPlayerScripts.Client` obsahuje `init.client.luau` (Rojo ho automaticky zkompiluje jako `LocalScript` s vnořenými `ModuleScript`y) a `ServerScriptService.Server` obsahuje `init.server.luau` (`Script`). Tím odpadá jakákoli nutnost ručně vkládat loader skripty do `.rbxlx`.

---

## 2. Princip autority a síťové komunikace

* **Server je jediná autorita (Server-Authoritative):**
  * Všechny fyzikální veličiny (tlaky v bar, průtoky, hladina v nádrži, teploty uzlů ohně, hustota kouře, zásoba vzduchu v IDP, zdraví hráče, stav ventilů a zapojení hadic) počítá a ukládá výhradně server.
  * Klient nikdy nemění atributy přímo; odesílá přes `RemoteEvent` pouze **záměr hráče** (např. *„přepni ventil proudnice“*, *„zvyš otáčky o +100 RPM“*, *„stříkám tímto směrem“*).
  * Server vždy ověří:
    1. Že hráč je naživu a má oprávnění (role mu patří nebo je daná role neobsazená).
    2. Že se fyzicky nachází v dosahu objektu (u čerpadla, rozdělovače, portu, dveří), pokud jde o manipulační akci.
    3. Že vstupní data (`number`, `Vector3`, `CFrame`) nejsou `NaN` ani mimo povolený rozsah.

* **Replikace stavu:**
  * Globální stav zásahu (režim, vítr, scénář) -> `ReplicatedStorage.SimulationState` (atributy). Úvodní menu používá `Phase` (`"Lobby"` \| `"Running"`), `RunId` (roste s každým zahájením), `PickedId` a `PickedVariant`.
  * Obsazení rolí -> `ReplicatedStorage.RoleAssignments`. Role se po připojení nepřidělují samy: hráč si ji vybere v menu, nebo dostane první volnou při zahájení.
  * Síťová vodní topologie (jednotlivé uzly a větve) -> `ReplicatedStorage.WaterBranches` (podsložky pro `Pump`, `LineB`, `Distributor`, `LineC1`, `LineC2`, `SupplyB`, každá se svými atributy `Pressure`, `Flow`, `Open`, `Connected`, `Length`, `Burst`).
  * Stav jednotlivých proudnic -> přímo atributy na konkrétní instanci `Tool` (`Proudnice`), viz [MODEL_CONTRACT.md](../docs/MODEL_CONTRACT.md), aby mohly současně fungovat 2 nezávislé proudy C1 a C2.
  * Ohniska, kouřové zóny a tepelné objekty -> přímo atributy na příslušných `BasePart` / `Model` ve `Workspace` (`Heat`, `Fuel`, `SurfaceTemp`, `SmokeDensity`, `IsOpen`, `ThermalCategory`).

### Katalog síťových událostí (`src/shared/Net/Remotes.luau`)
Všechny události jsou vytvářeny v `ReplicatedStorage.Remotes`:

| Název RemoteEventu | Směr | Payload (argumenty) | Účel |
| :--- | :--- | :--- | :--- |
| `SelectRole` | Client → Server | `roleId: string` | Volba/změna role (`VZ`, `S`, `H1`..`H4`). |
| `SelectScenario` | Client → Server | `scenarioId: string, variant: string` | Přímé spuštění nebo reset scénáře podle `ScenarioCatalog`. Přijme se jen od velitele (nebo od kohokoli, dokud je `VZ` volný). |
| `LobbyAction` | Client → Server | `action: "LeaveRole" \| "Join" \| "Pick" \| "Start", scenarioId: string?, variant: string?` | Úvodní menu. `Pick` a `Start` přijme server jen od velitele; `Start` doplní volné role, postaví scénu a celé družstvo nastoupí znovu. |
| `ConfirmCasStaging` | Client → Server | `pivotCFrame: CFrame` | Potvrzení taktického ustavení CAS. |
| `ToggleCasFeature` | Client → Server | `feature: "Handbrake" \| "Chocks" \| "Beacons"` | Zajištění CAS klíny, brzdou nebo zapnutí majáků. |
| `EquipGear` | Client → Server | `gearType: "PPE" \| "SCBA" \| "Vest" \| string` | Oblečení OOP/IDP nebo vyzvednutí `Tool` z rolety CAS. |
| `ToggleScbaMask` | Client → Server | – | Nasazení nebo sejmutí masky IDP (jen s přístrojem na zádech). |
| `PlaceEquipment` | Client → Server | `equipKind: "Rozdelovac" \| "PPV" \| "Kuzel" \| "Paska" \| "Zebrik", cframe: CFrame` | Položení rozdělovače, PPV ventilátoru nebo kuželu na zem, ustavení žebříku pod okno. |
| `SocketAction` | Client → Server | `socketId: string, action: "AttachHose" \| "ToggleValve" \| "AttachNozzle"` | Univerzální interakce s portem `WaterSocket`. |
| `DropHoseEnd` | Client → Server | `worldPos: Vector3` | Položení volného konce nesené hadice C/B na zem. |
| `UpdatePumpControl` | Client → Server | `control: string, value: any` | Ovládání panelu čerpadla: `MainPower`, `PtoActive`, `VacuumAuto`, ventily, `Rpm`, `TargetBar` (0 = ruční plyn). |
| `UpdateNozzleControl`| Client → Server | `control: "Open" \| "Flow" \| "Pattern", value: any` | Změna nastavení aktivní proudnice v ruce hráče. |
| `AimNozzle` | Client → Server | `origin: Vector3, dirUnit: Vector3` | Směr míření proudnice (15 Hz při otevřeném ventilu). |
| `SetBraceTarget` | Client → Server | `targetUserId: number?` | Zapnutí/vypnutí fyzického jištění střelce spoluhráčem H2. |
| `InteractHazardPoint`| Client → Server | `targetPart: BasePart` | Použití Halliganu (kapota/okno/vrata), uzavření LPG ventilu, odpojení EV. |
| `InstructorToast` | Server → Client | `ruleId: string, mlCode: string, message: string, severity: string` | Zobrazení instruktorského upozornění BŘ a zápis do Deníku zásahu. |

---

## 3. Jádro klíčových technických subsystémů

### 3.1 `WaterNetworkGraph` (Vícevětvová hydraulika)
Na rozdíl od jednoduchých proměnných v v1 řeší v2 vodní síť jako **orientovaný graf**:

```text
[Hydrant (volitelný)] ──(SupplyB)──▶ [Nádrž CAS 4000 l]
                                           │
                                     (Sání + PTO)
                                           ▼
                                    [Čerpadlo CAS]
                                     │          │
                              (Výtlak B1)  (Výtlak B2 - volný/záložní)
                                     │
                                 (Hadice B)
                                     ▼
                               [Rozdělovač]
                          ┌──────────┼──────────┐
                    (Ventil L)  (Ventil C)  (Ventil P)
                          │          │          │
                     (Hadice C1) (Hadice B) (Hadice C2)
                          ▼          ▼          ▼
                   [Proudnice 1] [Volný]  [Proudnice 2]
```

* **Výpočet v každém kroku (`10 Hz` pro stabilní replikaci, spotřeba podle `dt`):**
  1. **Přívod do nádrže:** Pokud je připojen aktivní hydrant a otevřen ventil plnění, doplňuje nádrž (např. `600–800 l/min` podle tlaku sítě) až do kapacity `4000 l`.
  2. **Výtlak čerpadla:** Pokud `PTO == true` a `TankValve == true` a `TankLevel > 0` a čerpadlo je zavodněné (`Primed`, zajistí vývěva):
     * Základní tlak $P_{pump}$ vychází z křivky otáček (`800–2800 RPM` → `1.5–14.0 bar`), dynamicky klesá při vysokém celkovém odběru (kavitace / pokles při otevření volného hrdla bez hadice).
  3. **Ztráty třením a rozdělení průtoku:**
     * Každý hadicový segment má skutečnou délku `L` (z pozic portů).
     * Tlaková ztráta v úseku $\Delta P = k_{type} \cdot \left(\frac{L}{20}\right) \cdot \left(\frac{Q}{Q_{ref}}\right)^2$.
     * Každá otevřená větev za rozdělovačem dostává výsledný tlak na proudnici $P_{nozzle} = \max(0, P_{dist} - \Delta P_C)$.
  4. **Volný výtok (nezapojená hadice / prasklá hadice):**
     * Otevřený ventil bez připojené hadice nebo prasklá hadice (`Burst = true` při trvalém tlaku `> 12 bar`) způsobí masivní únik vody (`400–600 l/min`), vizuální gejzír částic na místě úniku a pokles tlaku v celé síti.

### 3.2 `HoseService` + `HoseVisualController` (Walk-and-Lay bez fyzických glitchů)
* **Proč ne `RopeConstraint`?** V Robloxu `RopeConstraint` mezi dvěma díly nebo s postavou způsobuje škubání, zasekávání o kolize a vypadá jako tenká rovná struna.
* **Řešení v2:**
  * Server eviduje pouze logický záznam hadice: `{ Id, Type = "B"|"C", StartSocket, EndSocketOrCarrier, ControlPoints: {Vector3}, Sections, Joints, MaxLength, CurrentLength, Pressure, Burst }`.
  * Během nesení hadice (`Carrier = Player`) server vzorkuje pozici hráče každých ~2.5 studs do `ControlPoints` (omezuje délku na max. `20 m` na hadici; při natažení na maximum zastaví další prodlužování a upozorní HUDem, že je třeba hadici položit nebo napojit další díl).
  * **Klient** vykresluje hadice lokálně pomocí sítě plynulých `Beam` segmentů (s texturou požární hadice, šířkou měnící se podle tlaku – plochá prázdná hadice vs. kulatá natlakovaná hadice!) ukotvených na terén pomocí lehkého raycastu dolů (`-Y`). Výsledek: **0 fyzikálních kolizí, 0 lagů serveru, realistické ležení hadice po cestě, kudy hasič skutečně šel.**
  * **Pohyb s připojenou proudnicí a odložení:**
    * Když má hráč v ruce `Proudnice` napojenou na koncovku hadice C (`AttachedSocketId`), koncový bod hadice plynule sleduje ruku hasiče až do vyčerpání délky hadice (`20 m` od rozdělovače). Při dosažení maximální délky server jemně omezí další vzdalování hráče od rozdělovače a zobrazí upozornění na napnutou hadici.
    * Pokud hráč proudnici schová do batohu nebo odpojí (`Q` / tlačítko odpojit), koncovka hadice C s připojenou proudnicí zůstane ležet na zemi na daném místě jako aktivní `WaterSocket`, odkud ji může kdokoli znovu zvednout.

### 3.3 `NozzleServerService` + `FireService` (Okluze, kužel a kompartmentální oheň)
* **Míření a okluze:**
  * Klient s proudnicí posílá při otevřeném ventilu směrový vektor kamery/zaměřovače (omezeně 15–20 Hz).
  * Server spočítá původ z ústí proudnice a provede **svazek raycastů (střed + obvod kužele)** proti prostředí:
    * Pokud raycast narazí na zavřenou kapotu, dveře auta, zeď nebo zavřená vrata garáže, voda **nezasáhne** ohniska skrytá za překážkou (pouze ochlazuje vnější povrch zasaženého dílu).
    * Klient dostane přesný dopadový bod / dosah pro zkrácení vodního paprsku (voda se vizuálně rozpráší o překážku).
* **Kompartmentální model ohně a kouře:**
  * Každé ohnisko (`FireNode`) má:
    * `Fuel` (0–100 %, pevné hořlavé jádro),
    * `Heat` (°C, aktuální teplota jádra),
    * `IgnitionTemp` (teplota samovznícení – pokud `Fuel > 0` a `Heat` klesne pod `IgnitionTemp`, plamen zhasne, ale při vysoké zbytkové teplotě okolí nebo u **EV baterie** může dojít k opětovnému rozhoření / thermal runaway!),
    * `FuelClass`: `"Solid"` | `"Liquid"` | `"GasLeak"` | `"BatteryHV"`.
  * Každý uzavřený prostor (garáž / kabina) má objekt `CompartmentZone` s:
    * `CeilingGasTemp` (°C – teplota horké kouřové vrstvy pod stropem),
    * `SmokeDensity` (0–1),
    * `OxygenLevel` (pro simulaci dušení požáru vs. backdraftu při náhlém otevření vrat).

### 3.4 `ThermalCameraController` (FLIR ViewportFrame)
* Při držení nástroje `Termokamera` a zamíření (RMB) se na klientovi zobrazí HUD okno (či hledáček) s vnořeným `ViewportFrame`, který zrcadlí okolní scénu ve zjednodušených klonech modelů s materiálem `SmoothPlastic`/`Neon` přebarveným podle reálných teplotních atributů `Heat` / `SurfaceTemp` / `CeilingGasTemp`.
* Středový kříž posílá lokální raycast a čte přesnou teplotu zaměřeného povrchu (včetně teploty za zavřenými vraty garáže nebo teploty baterie pod podvozkem EV).

### 3.5 `StagingService` (Taktické ustavení CAS bez driving fyziky)
* Na začátku scénáře vybere Strojník (nebo první připojený hráč) pozici a orientaci CAS z ptačí/izometrické kamery v okolí zásahu:
  * Zelený/červený průhledný hologram CAS kontroluje pouze kolize se stavbami a silnicí (zda je prostor průjezdný).
  * Zobrazuje **live vzdálenost k místu události** a **ukazatel směru větru**, ale **nebrání hráči umístit CAS špatně** (např. 5 m od auta nebo po větru) – v duchu Free Sandboxu se pak projeví fyzikální následek a instruktorské upozornění.
  * Po potvrzení (`Klik` / `Enter`) server usadí model CAS na vybrané místo a přepne hráče do standardní 3D postavy u kabiny.
