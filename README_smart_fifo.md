# Smart-FIFO asynchrone avec IA predictive - DE0-Nano

Carte : Terasic DE0-Nano (Cyclone IV E EP4CE22F17C6N). Langage : VHDL-93.

## Contenu du dossier

| Dossier | Fichier | Role |
|---|---|---|
| vhdl/ | async_ram.vhd | RAM double port, 2 horloges |
| vhdl/ | gray_pointer.vhd | Pointeurs, code Gray, synchroniseurs, flags full/empty |
| vhdl/ | fifo_ai_engine.vhd | IA : neurone a poids entiers + seuil |
| vhdl/ | smart_async_fifo_top.vhd | Assemble tout (le coeur) |
| vhdl/ | pll_clocks.vhd | PLL 50 MHz -> 100 MHz (wr_clk) et 35 MHz (rd_clk) |
| vhdl/ | de0nano_top.vhd | Top de la carte : trafic + LEDs + interrupteurs |
| sim/ | smart_async_fifo_tb.vhd | Testbench (2 horloges asynchrones 10 ns / 17 ns) |
| sim/ | run_ghdl.sh, run_modelsim.do | Lancer la simulation |
| python/ | smart_fifo_calib.py | Calibrage des poids et seuils |
| quartus/ | de0nano.qpf/.qsf/.sdc | Projet Quartus, broches, contraintes |
| quartus/ | build_and_program.sh | Compiler et programmer en une commande |

## Etape 1 - Calibrer l'IA avec Python (sans carte)

    pip install numpy matplotlib
    cd python
    python smart_fifo_calib.py --fast          # test rapide (30 000 cycles)
    python smart_fifo_calib.py                 # complet (1 a 2 minutes)
    python smart_fifo_calib.py --short --plot  # rafales courtes + graphique

A la fin, le script imprime une ligne `W_FILL => .., W_WR => .., ...`.
Copiez ces valeurs dans le `generic map` de `u_fifo` dans `vhdl/de0nano_top.vhd`.
Interpretez aussi la ligne "apport du neurone vs seuil F seul" : si elle montre
que W_WR = W_RD = 0, les vitesses d'ecriture/lecture n'apportent rien sur votre
modele de trafic. C'est un resultat a mentionner dans votre rapport.

## Etape 2 - Simuler le coeur (sans carte, sans Quartus)

Option A : GHDL + GTKWave (gratuits)

    cd sim
    ./run_ghdl.sh

Option B : ModelSim / Questa (inclus avec Quartus) : `do run_modelsim.do`

Resultat attendu dans la console : messages PHASE 1 a 4, puis
`FIN DE SIMULATION : ecrits=N lus=N erreurs=0`. Aucun message "ECHEC".

## Etape 3 - Installer Quartus Prime Lite

1. Creez un compte gratuit sur le site Intel (FPGA / Quartus Prime Lite Edition).
2. Telechargez une version stable (par exemple 20.1.1 ou 21.1) : "Quartus Prime Lite"
   + support du peripherique **Cyclone IV**. Le Programmer est inclus.
3. Installez. Sous Windows, le pilote USB-Blaster s'installe avec Quartus
   (sinon : Gestionnaire de peripheriques -> USB-Blaster -> pilote dans
   `quartus/drivers/usb-blaster`).

## Etape 4 - Compiler le projet

Methode graphique :
1. Quartus : File -> Open Project -> `quartus/de0nano.qpf`.
2. Processing -> Start Compilation (ou Ctrl+L). Duree : 1 a 3 minutes.
3. Le fichier genere est `quartus/output_files/de0nano.sof`.

Methode ligne de commande : `quartus/build_and_program.sh` (compile puis programme).

Si Quartus refuse `pll_clocks.vhd` (PLL ecrite a la main) :
1. Retirez ce fichier du projet (Project -> Add/Remove Files).
2. Tools -> IP Catalog -> ALTPLL. Nom : `pll_clocks`, langage VHDL.
3. inclk0 = 50 MHz. Decochez "areset" et "pllena", gardez "locked".
4. c0 : multiplication 2, division 1 (100 MHz). c1 : multiplication 7, division 10 (35 MHz).
5. Finish, ajoutez le fichier genere au projet, recompilez.

## Etape 5 - Programmer la carte

1. Branchez la DE0-Nano en USB (cable mini-USB).
2. Tools -> Programmer. Hardware Setup -> USB-Blaster. Mode : JTAG.
3. Add File -> `output_files/de0nano.sof`, cochez Program/Configure, Start.
   (Le .sof est volatil : reprogrammer apres chaque mise hors tension.)

## Etape 6 - Utiliser la demo sur la carte (sans interrupteurs)

| Element | Fonction |
|---|---|
| KEY0 | Reset (appui = reset) |
| KEY1 | Change de mode a chaque appui : 0 repos, 1 rafale + lecture 1/2, 2 rafale + lecture 1/4, 3 rafale + lecture 1/8, puis retour a 0 |
| LED0 | ai_warning (alerte precoce) |
| LED1 | full |
| LED2 | empty |
| LED3 | erreur de donnees (doit rester eteinte) |
| LED7..4 | Remplissage F de la FIFO en binaire (0 a 15), LED7 = bit de poids fort |

Apres programmation, le mode est 0 (repos) : LED2 (empty) allumee, les autres eteintes (ou F tres faible).
Appuyez sur KEY1 jusqu'au mode 3 : F monte, LED0 s'allume, puis LED1 (full).
Appuyez encore sur KEY1 pour revenir au mode 0 : la FIFO se vide.
Boutons KEY : niveau haut au repos, bas quand on appuie (manuel DE0-Nano, section 3.2).

## Problemes frequents

- "Top-level entity not found" : le top doit etre `de0nano_top` (deja regle dans le .qsf).
- Pas de USB-Blaster dans le Programmer : installer le pilote USB-Blaster, changer de cable/port.
- Erreur sur une broche : les PIN_xx du .qsf ont ete verifies avec le manuel DE0-Nano (tables 3-1 a 3-3).
- Timing Analyzer ne trouve pas `*pll1|clk[0]` : Report Clocks pour lire les vrais noms et adapter `de0nano.sdc`.

## Etat de verification (a lire)

- Le script Python a ete execute avec succes (modes --fast et --fast --short).
- Le VHDL n'a PAS pu etre compile ni simule dans l'environnement de redaction
  (ni GHDL ni Quartus disponibles). Il a ete relu mais peut contenir des erreurs de
  syntaxe : si le compilateur signale quelque chose, transmettez le message exact.
- Le wrapper utilise les poids calibres (2, 0, 0, 0, 24, 8) issus du script ; le neurone complet theorique est (4, 2, 2, 0, 56, 44).
