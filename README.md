# FireTrainer

Výcviková hra pro hasičské družstvo 1+5 v prostředí Roblox. Jeden až šest hráčů dojede s CAS k zásahu, zajistí místo, natáhne vedení, obsluhuje čerpadlo, hasí a zachraňuje osoby. Postupy vycházejí z Bojového řádu jednotek PO. Chyby mají ve hře následky a hra k nim ukáže upozornění s odkazem na metodický list.

Hra je ve vývoji. Slouží jako doplněk výcviku, nenahrazuje praktický výcvik ani platné předpisy.

**Scénáře:** požár rodinného domu, požár auta (benzin, LPG, elektromobil), požár v garáži, požár trafostanice se spadlým vedením a únik nebezpečné látky (rozpracovaný).

- [Jak hru spustit](#jak-hru-spustit)
- [Jak se Roblox ovládá](#jak-se-roblox-ovládá)
- [Ovládání hry](#ovládání-hry)
- [První zásah krok za krokem](#první-zásah-krok-za-krokem)
- [Když něco nejde](#když-něco-nejde)
- [Pro vývojáře](#pro-vývojáře)
- [Licence](#licence)

## Jak hru spustit

Potřebujete počítač s Windows nebo macOS, klávesnici a myš s kolečkem. Hra je připravená pro klávesnici a myš, na telefonu a tabletu ji nezkoušejte.

Hra zatím není zveřejněná na webu Robloxu, proto se spouští v programu Roblox Studio, který je zdarma.

1. Založte si účet na [roblox.com](https://www.roblox.com/).
2. Nainstalujte Roblox Studio podle [oficiálního návodu](https://create.roblox.com/docs/studio/setup) a přihlaste se v něm svým účtem.
3. Stáhněte hru: otevřete soubor [FireTrainer_v2.rbxlx](FireTrainer_v2.rbxlx) a vpravo nahoře nad ním klikněte na ikonu stažení („Download raw file“).
4. Ve Studiu otevřete stažený soubor přes nabídku **File** (otevření souboru z počítače). Většinou stačí i dvojklik na soubor.
5. Stiskněte **F5** nebo tlačítko **Play** nahoře. Po chvíli se objeví úvodní menu hry.
6. Hru ukončíte klávesami **Shift + F5** nebo tlačítkem **Stop**. Když se Studio při zavírání zeptá na uložení, nic neukládejte.

**Více hráčů na jednom počítači (na vyzkoušení):** v nabídce vedle tlačítka Play zvolte **Server & Clients**, nastavte počet hráčů a stiskněte **F7**. Pro každého hráče se otevře vlastní okno. Všechna zavřete tlačítkem **End Session**.

### Více hráčů na různých počítačích (soukromý test na Robloxu)

Hra je na více skutečných hráčů připravená (společné lobby, funkce 1+5, přepínání rolí, synchronizované hadice i nosítka). Pro test na více zařízeních:

1. Otevřete [FireTrainer_v2.rbxlx](FireTrainer_v2.rbxlx) v Roblox Studiu.
2. Zvolte **File → Publish to Roblox…**, vytvořte novou hru a zaškrtněte zařízení **Computer**.
3. V **Home → Game Settings**:
   - **Permissions:** přepněte na **Friends** (nebo přidejte konkrétní testery / skupinu), aby hra zůstala skrytá veřejnosti.
   - **Places → Edit → Max Players:** nastavte **6** (družstvo 1+5).
4. Pošlete spoluhráčům odkaz na hru na `roblox.com` (případně zdarma zapněte **Private Server** pro vlastní družstvo). Po připojení si každý v úvodním menu vybere svou funkci.

## Jak se Roblox ovládá

Tohle platí skoro ve všech hrách na Robloxu.

| Co chcete udělat | Jak |
| --- | --- |
| Jít dopředu, dozadu, doleva, doprava | `W`, `S`, `A`, `D` |
| Skočit | mezerník |
| Rozhlédnout se | držte **pravé** tlačítko myši a pohybujte myší |
| Otočit pohled bez myši | šipky vlevo a vpravo |
| Přiblížit nebo oddálit pohled | kolečko myši, nebo `I` a `O` |
| Použít věc v ruce, kliknout na tlačítko | **levé** tlačítko myši |
| Nabídka Robloxu (nastavení, odchod) | `Esc` |
| Celá obrazovka | `F11` |

**Pohled z vlastních očí a zezadu:** točte kolečkem myši k sobě a od sebe. Když pohled přiblížíte úplně, díváte se očima hasiče a rozhlížíte se pouhým pohybem myši. Oddálením se vrátíte za postavu. Venku je přehlednější pohled zezadu, v domě a v kouři pohled z očí.

**Žebřík:** jděte přímo proti němu a držte `W`. Postava po něm začne lézt sama.

**Zkuste si to nejdřív nanečisto:** projděte se, rozhlédněte se pravým tlačítkem a přepněte si oba pohledy. Zabere to dvě minuty a zásah pak půjde lépe.

## Ovládání hry

**Nejdůležitější pravidlo:** když přijdete k něčemu, co jde použít, objeví se nad tím bublina s písmenem a popisem, například `E` Otevřít roletu. Stiskněte tu klávesu a **chvilku ji držte**, dokud se kroužek nedoplní. Klávesy si tedy nemusíte pamatovat, vždy platí ta v bublině.

### Úvodní menu

Vlevo klikněte na svou funkci v družstvu, vpravo se volí scénář. Zásah spouští velitel tlačítkem **ZAHÁJIT ZÁSAH**. Dokud velitel není obsazený, může scénář vybrat a zahájit kdokoli. Do menu se vrátíte tlačítkem **Menu** v horní liště.

### Jízda s CAS

Řídí strojník. Když není obsazený, řídí první hráč. Kabinové klávesy platí jen ve voze.

| Klávesa | Co dělá |
| --- | --- |
| `W` | plyn |
| `S` | brzda, po zastavení couvání |
| `A`, `D` | zatáčení |
| mezerník | brzda |
| `T` | přepnout pohled: za vozem, z kabiny, couvací |
| `V` | majáky |
| `N` | siréna |
| `Z`, `X`, `C` | sváděcí rampa vlevo, na obě strany, vpravo |
| `P` | zaparkovat a zabrzdit, dalším stisknutím znovu vyjet |
| `E` | vystoupit (až po zaparkování), nebo převzít řízení |

### Hasič u zásahu

| Klávesa | Co dělá |
| --- | --- |
| `E` | hlavní akce podle bubliny: otevřít roletu, nastoupit do kabiny, připojit hadici, otevřít dveře, vzít osobu do náruče |
| `P` | u skříně na levém boku CAS obléct IDP, delším podržením ho odložit |
| `U` | u levého zadního kola CAS založit klíny a zapnout majáky, delším podržením klíny odebrat |
| `F` | sebrat věc ze země, otevřít panel čerpadla, vyměnit láhev, odnést žebřík |
| `G` | odložit to, co nesete |
| levé tlačítko myši | položit na zem rozdělovač, kužel, pásku, ventilátor nebo žebřík |
| `M` | nasadit nebo sundat masku IDP |
| `V` | vybrat jiné místo připojení, když je jich v dosahu víc |
| `H` | smotat hadici bez tlaku |
| `T` | táhnout osobu po zemi |
| `Tab` | deník zásahu |
| `1` | vysílačka velitele |

Hasič nese vždy jen jednu věc. Když hra hlásí plné ruce, odložte věc klávesou `G` nebo ji vraťte do rolety.

### Vysílačka

Vysílačku má velitel. Když jeho funkce není obsazená, může ji použít kdokoli. Otevřete ji klávesou `1` nebo tlačítkem nahoře vedle lišty a hlášení vyberte myší, nic se nepíše. Vlevo jsou hlášení v pořadí, v jakém po sobě následují: modré je na řadě, zelené už je ohlášené. Vpravo přivoláte další složky. **Sanitka na místě není od začátku**, přijede asi 40 sekund po zavolání. Totéž platí pro policii, hasiče na nebezpečné látky a techniky elektřiny a plynu: bez přivolání nepřijede nikdo.

Pořadí hlášení:

1. příjezd na místo (`02`)
2. výsledek průzkumu: co se stalo a jestli je někdo ohrožený
3. lokalizace požáru (`03`)
4. likvidace požáru (`04`)
5. předání místa majiteli (`57`), uživateli (`58`) nebo policii (`59`)
6. odjezd (`05`)

Když hlášení vyberete předčasně nebo nesprávně, neprojde a hra napíše proč. Při úniku nebezpečné látky se lokalizace a likvidace nehlásí, místo převezme předurčená jednotka asi 2 minuty po přivolání.

Přivolané vozy kužely a pásku objedou. Když je silnice uzavřená celá, zastaví před uzávěrou a zraněného předáte tam.

### Nosítka

V CAS jsou jedna nosítka, leží složená na střeše vedle žebříku. Na střechu se leze po žebříku na zádi vozu.

| Klávesa | Co dělá |
| --- | --- |
| `R` | vzít nosítka ze střechy CAS nebo ze země, na střeše je zase vrátit |
| `G` | položit nosítka; při nesení osoby položí jen váš konec |
| `F` (držet) | u položených nosítek naložit zraněnou osobu, nebo ji sundat |
| `E` | uchopit nosítka s osobou u hlavy nebo u nohou, u vozu záchranky osobu předat |

Prázdná nosítka unese jeden hasič. S osobou je nesou dva, každý na jednom konci, a jdou pomocí `W`, `S`, `A`, `D` stejným směrem. Když jeden svůj konec položí, druhý čeká, až ho někdo znovu zvedne, nebo položí i svůj. V domě sneste osobu z patra v náruči a na nosítka ji naložte až v přízemí. S nosítky v ruce se nedá nastoupit do kabiny.

### Proudnice

| Klávesa | Co dělá |
| --- | --- |
| levé tlačítko myši | otevřít nebo zavřít |
| `Q` | změnit průtok |
| `R` | změnit tvar proudu: kompaktní, roztříštěný, ochranná clona |
| `X` | odpojit od hadice |
| `B` (držet) | jistit kolegu s proudnicí, stůjte těsně u něj a proudnici sami nedržte |

Voda míří na střed obrazovky. Směr měníte otáčením pohledu. V pohledu zezadu se s proudnicí nebo hasicím přístrojem v ruce kamera posune hasiči přes pravé rameno, aby na střed bylo vidět. Kroužek ukazuje, kam voda dopadne. Kompaktní proud letí obloukem a klesá, na větší dálku proto miřte trochu výš. Roztříštěný proud dosáhne asi 9 m.

U hořícího auta je pod kroužkem řádek, na co míříte a jestli voda oheň zasahuje. Zelený text znamená, že voda zasahuje oheň, oranžový, že k ohni nedojde, a červený, že proud rozstřikuje hořící benzin. Do hořící louže benzinu vedle auta nestříkejte kompaktním proudem, použijte roztříštěný.

### Hasicí přístroje

V levé roletě CAS s hadicemi je jeden práškový a jeden CO2 přístroj.

| Klávesa | Co dělá |
| --- | --- |
| levé tlačítko myši (držet) | hasit, miřte na spodek plamenů; kroužek ukazuje, kam hasivo dopadne |
| `G` | odložit na zem, zbytek náplně zůstane |
| `F` | sebrat ze země |

- **Dosah a náplň:** prášek dosáhne asi 5 m a vydrží 18 sekund, CO2 asi 3 m a 14 sekund. Zbytek náplně ukazuje okno vpravo dole.
- **Prázdný přístroj** vraťte do levé rolety, vymění se za plný.
- **Dohasit vodou:** pevné látky po přístroji dál žhnou a za chvíli se znovu rozhoří. Baterii elektromobilu přístroj neuhasí.
- **Trojitá ochrana:** u požárů aut a úniku látky je to jeden z kroků zásahu. Splní se, když u místa zásahu připravíte proud pod tlakem, práškový i CO2 přístroj. U auta stačí do 10 m od něj, u úniku látky je nechte u hranice zóny.

### Trafostanice a spadlé vedení

Technika elektřiny přivolá velitel vysílačkou (`1`). Dokud vedení nevypne, nechoďte ke spadlému vodiči blíž než 30 m a nehaste. Dole na obrazovce vidíte vzdálenost od vodiče.

| Klávesa | Co dělá |
| --- | --- |
| `C` | krátké kroky a zpět na běžnou chůzi; do 20 m od vodiče běžný krok zraňuje |
| `E` | u vozu provozovatele převzít vypnuté pracoviště, na konci předat místo |

Po vypnutí uhaste olej pod stanicí přístrojem CO2 a transformátor na stožáru roztříštěným proudem ze vzdálenosti asi 6 m.

### Čerpadlo a rozdělovač

Panel čerpadla je vzadu na CAS (`F`) a ovládá se myší. Pořadí:

1. založit klíny (`U`)
2. hlavní vypínač
3. pomocný pohon při volnoběhu
4. sání z nádrže
5. vývěva (zavodnění)
6. otevřít výtlak, ke kterému vede hadice
7. nastavit tlak 6 až 8 bar

U rozdělovače otevírají levý, střední a pravý výstup klávesy `J`, `K` a `L`, nebo páky v okně myší.

## První zásah krok za krokem

Pro začátek zvolte **Požár auta: benzin**.

1. V menu klikněte na funkci **Strojník**, vyberte scénář a dejte **ZAHÁJIT ZÁSAH**.
2. Dojeďte k místu zásahu a zastavte aspoň 10 m před hořícím autem, ne po větru. Stiskněte `P` a pak `E`.
3. U levého zadního kola CAS založte klíny (`U`), majáky se zapnou s nimi. Z pravé rolety (`E`) vezměte kužely a postavte je na silnici v obou směrech. První auto přijede asi za 40 sekund.
4. U skříně na levém boku si oblečte IDP (`P`) a klávesou `M` nasaďte masku. K autu se jde už s ní.
5. Projděte kolem auta z obou stran a zjistěte druh pohonu a jestli v něm někdo není.
6. Z levé rolety vezměte rozdělovač a položte ho mezi CAS a auto.
7. Vezměte hadici B, připojte ji na výtlak CAS a druhý konec doneste ke vstupu rozdělovače.
8. Vezměte hadici C, připojte ji na výstup rozdělovače a na její konec nasaďte proudnici.
9. Zapněte čerpadlo a otevřete výstup rozdělovače.
10. Z levé rolety přineste práškový a CO2 přístroj a položte je (`G`) do 10 m od auta.
11. S proudnicí v ruce zamiřte na oheň a klikněte levým tlačítkem. Motor hasí proud až po otevření kapoty Halliganem z pravé rolety.

Další kroky ukazuje přehled vlevo na obrazovce. Ve více lidech si práci rozdělte podle funkcí.

### Na co myslet v dalších scénářích

Kroky v přehledu jsou v doporučeném pořadí podle Bojového řádu.

- **Rodinný dům:** zajistěte CAS a obejděte dům ze všech čtyř stran. Než otevřete dveře, vypněte elektřinu a plyn a mějte u vchodu proud pod tlakem. Zásah skončí až po odvětrání: prorazte okno a ke vchodu postavte ventilátor.
- **Garáž:** nejdřív ji prohlédněte zvenku od vrat i od zadního okna. Před otevřením vrat mějte proud pod tlakem a proražené zadní okno.
- **Únik nebezpečné látky:** dekontaminační stanoviště a trojitou ochranu připravte dřív, než kdokoli vstoupí do zóny. Do zóny jen s maskou. Kdo v ní byl, nakonec se opláchne.

## Když něco nejde

| Potíž | Řešení |
| --- | --- |
| Postava nereaguje na klávesy | Klikněte myší do okna hry. Zavřete otevřené menu nebo chat. |
| Bublina s klávesou se neukáže | Pojďte blíž a stůjte čelem k věci. U boku CAS se ukazuje jen to, před čím stojíte. Do kabiny nastoupíte jen s prázdnýma rukama. |
| Klávesa v bublině nic nedělá | Držte ji, dokud se kroužek nedoplní. |
| Neteče voda | Zkontrolujte klíny, zavodnění, výtlak na CAS, výstup rozdělovače a nakonec proudnici. |
| CAS nejde rozjet | Odpojte hadice, odeberte klíny a vypněte pomocný pohon. |
| Ubývá zdraví | Nasaďte masku (`M`) a odejděte z kouře nebo od ohně. |

## Pro vývojáře

Veškerý kód je ve složce `src/` v jazyce Luau a do souboru hry ho skládá [Rojo](https://rojo.space/) 7:

```sh
rojo build default.project.json -o FireTrainer_v2.rbxlx
```

| Cesta | Obsah |
| --- | --- |
| `src/server`, `src/client`, `src/shared` | kód serveru, hráče a společný |
| `tests/` a ostatní `*.project.json` | automatické testy a jejich sestavení |
| `tools/DvaHraci.plugin.luau` | plugin do Studia, spustí test ve dvou hráčích |
| [Instruction.md](Instruction.md) | podrobné zadání hry |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | technický popis |
| [znalostni_baze.md](znalostni_baze.md) | přehled použitých předpisů |

Složka `zdroje/` s metodickými listy, na kterou přehled předpisů odkazuje, v repozitáři není. Původní dokumenty najdete na webech uvedených v přehledu.

## Licence

Vlastní kód a dokumentace jsou pod [licencí MIT](LICENSE): smíte je používat, upravovat i šířit, když zachováte text licence.

Licence MIT se **nevztahuje** na obsah, který autorovi nepatří:

- **Zvuky.** Hra je přehrává z knihovny Robloxu podle čísla, zvukové soubory v repozitáři nejsou. Hudba a zvuky, které Roblox tvůrcům licencuje, se smějí používat jen na Robloxu a Roblox může povolení odvolat.
- **Textury kouře a ohně, postavy a Roblox Studio.** Patří společnosti Roblox a řídí se jejími podmínkami.
- **Předpisy a metodické listy.** Práva mají jejich vydavatelé.

Modely techniky a vybavení skládá kód hry ze základních tvarů, cizí modely z knihovny Robloxu v repozitáři nejsou.

Podle [podmínek Robloxu](https://en.help.roblox.com/hc/en-us/articles/115004647846-Roblox-Terms-of-Use) zůstávají tvůrci autorská práva k tomu, co vytvořil, a Roblox od něj dostává nevýhradní licenci (Creator Terms, část o User-Generated Content). Vlastní kód proto může být zároveň pod MIT. Pravidla pro zvuky jsou tamtéž v části Music on Roblox. Vycházíme ze znění účinného od 19. května 2026, které je [přílohou zprávy pro stát New York](https://ag.ny.gov/sites/default/files/social-media-policy-report/2026-q1q2-roblox-corporation-policy-1.pdf). Nejde o právní radu.

FireTrainer není produktem společnosti Roblox a není s ní nijak spojený.
