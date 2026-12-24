# Clarinha — Plano de funcionalidades

Gatinha pixel art que vive na tela do Mac, inspirada na Clarinha de verdade.
Stack: Swift + AppKit (Swift Package, sem Xcode), sprites em texto.

Legenda de status: ✅ feito · ⏳ próximo · ⬜ planejado · ❌ removido

---

## Fase 1 — Primeira versão ✅
| Funcionalidade | Status |
|---|---|
| Janela transparente, sem borda, sempre por cima, em todos os Spaces | ✅ |
| Anda pela parte de baixo da tela (acima do Dock), vira para a direção do movimento | ✅ |
| Fica parada e pisca de vez em quando | ✅ |
| Dorme deitada, com "z z" animado | ✅ |
| Máquina de estados com aleatoriedade (andar / parar / dormir) | ✅ |
| Ícone 🐱 na barra de menu com "Sair" | ✅ |

## Fase 2 — Interação ✅
| Funcionalidade | Como |
|---|---|
| **Clicar nela → ronrona** | Janela passa a aceitar clique só sobre os pixels do gato (hit-test por pixel); som de ronrono em loop curto + animação de olhos fechados/corpo vibrando |
| **Arrastar e soltar** | `mouseDragged` move a janela; sprite "pendurada" enquanto segura; ao soltar, cai com gravidade até o chão (ou até uma janela, depois da fase 3) |
| **Novas animações** | Se lambendo, se espreguiçando, sentada de frente, caindo, pendurada |
| **Seguir o mouse (modo caça)** | De vez em quando entra em estado "caçando": agacha, balança o rabo, corre até o cursor e dá um pulo |

## Fase 3 — Mundo: andar nas janelas ✅ (precisa de teste manual)
| Funcionalidade | Como |
|---|---|
| **Detectar janelas abertas** | `CGWindowListCopyWindowInfo` → posição e tamanho das janelas visíveis, atualizado ~2x por segundo |
| **Subir e andar sobre a barra de título** | Bordas superiores das janelas viram "plataformas"; ela pula até uma, anda por cima, desce pulando |
| **Cair quando a janela some/move** | Se a plataforma sumir ou mudar de lugar, entra em estado de queda |
| **Subir pela parede** ✅ | Janela alta (> 380 pt) e perto de uma borda da tela: pula na borda, agarra (sprite `wall`, assets/gemini/parede.jpeg), toma impulso e cai no topo da janela. Menu: "Subir numa janela agora" |
| **Vários monitores** | Escolhe a tela onde está; pode atravessar entre telas pelas bordas |

## Fase 4 — Função de pausa ("deita no seu código") ❌ removida a pedido (v0.7): não bloqueia mais a tela
| Funcionalidade | Como |
|---|---|
| **Medir tempo de uso contínuo** | `CGEventSource.secondsSinceLastEventType` a cada poucos segundos; zera o contador se ficar X min sem input |
| **Depois de 2h sem pausa, deita na janela ativa** | Descobre a janela da frente, anda até o centro dela e deita grande (sprite ampliado) em cima do conteúdo |
| **Só sai quando você levanta** | Fica até detectar ~5 min sem mouse/teclado; ao voltar, ela se espreguiça e vai embora |
| **Configurável** | Tempo de trabalho, duração da pausa, ligar/desligar, "soneca" de 15 min no menu |

## Fase 5 — A cara da Clarinha ✅ (sprites do Gemini em assets/gemini, convertidos por tools/import_art.py; sons reais pendentes)
| Funcionalidade | Como |
|---|---|
| **Sprites baseados nela** | A partir de fotos: cor, manchas, olhos. Redesenho de todos os frames |
| **Paleta própria** | Trocar `Palette` pelas cores dela |
| **Sons reais (opcional)** | Gravar o miado e o ronrono da Clarinha |
| **Personalidade** | Ajustar probabilidades ao jeito dela (mais dorminhoca? mais curiosa?) |

## Fase 6 — Extras ⬜
| Funcionalidade | Como | Observação |
|---|---|---|
| **Dormir quando o Mac está ocioso** ✅ | `IdleMonitor`: 3 min sem mouse/trackpad e sem digitação de verdade (≥ 3 teclas em 5 s); teclas isoladas, como o script do Teams que aperta espaço a cada 30 s, não contam. Ao voltar, ela se espreguiça | Feito (v0.7) |
| **Miar quando chega notificação** | Sem API pública para ler notificações de outros apps; alternativas: reagir a eventos que o app consegue ver (ex.: ícone do Dock pulando, app de mensagens ganhando foco) ou integração específica (ex.: Mail via AppleScript) | Precisa pesquisa |
| **Derrubar uma caneca** 😼 ✅ | Caneca (assets/gemini/caneca.jpeg) perto da beirada de uma janela; ela vai até lá, olha para você e derruba; quebra no chão. Sozinha ~1x/45 min ou pelo menu | Feito (v0.7) |
| **Derrubar um ícone da área de trabalho** | Ela empurra um ícone com a pata; via AppleScript no Finder para mudar a posição do item, ou só uma animação falsa do ícone caindo | Precisa de permissão de Automação; versão "falsa" é mais segura |
| **Reagir ao horário** | Mais ativa de noite, dorme mais à tarde | Simples |
| **Petisco e água** ✅ | Pote no chão; come/bebe 60 s com gestos sorteados (comendo_8 / bebendo_8, cabeça baixa ao beber), pote pela metade aos 30 s, vazio fica 15 s e some. Petisco ~1x/90 min, água ~1x/45 min, ou pelo menu | Feito (v0.7) |

## Fase 7 — Virar um app de verdade ✅ (v1.0)
| Funcionalidade | Como |
|---|---|
| **Empacotar como `.app`** ✅ | `tools/make_app.sh` (build release, `Info.plist` com `LSUIElement`, ícone gerado da própria sprite, assinatura ad-hoc); `--instalar` copia para /Applications |
| **Abrir ao iniciar o Mac** ✅ | `SMAppService.mainApp` com opção no menu (só no `.app`) |
| **Preferências salvas** ✅ | `UserDefaults`: tamanho, som do ronrono |
| **Menu completo** ✅ | Chamar a Clarinha, Tamanho (P/M/G), Som do ronrono, Abrir ao iniciar, submenu Brincar, Sair |
| **Some em tela cheia** ✅ | App da frente com janela do tamanho da tela (jogos, vídeo): ela, a caneca e os potes somem e ela fica pausada |
| **Uma Clarinha só** ✅ | Abrir o app de novo não cria uma segunda gata |

---|---|
| **Empacotar como `.app`** | Script que gera o bundle com `Info.plist` (`LSUIElement`, sem ícone no Dock) e ícone próprio |
| **Abrir ao iniciar o Mac** | `SMAppService.mainApp.register()` com opção no menu |
| **Preferências salvas** | `UserDefaults`: tamanho, velocidade, tempos da pausa, sons on/off |
| **Menu completo** | Chamar a Clarinha, mandar dormir, tamanho (P/M/G), pausa on/off, sons on/off, sobre, sair |

---

## Riscos e pontos a validar
- **Permissões do macOS**: posição das janelas costuma vir sem permissão, mas nome/título exige *Gravação de Tela*. Validar no macOS 27 na fase 3.
- **Apps em tela cheia**: o `.fullScreenAuxiliary` deve deixá-la aparecer; testar com jogos (PoE2/CS2), onde talvez seja melhor ela **sumir** automaticamente.
- **Desempenho**: o timer a 30 fps está leve; com detecção de janelas, manter a consulta em ~2 Hz.
- **Notificações**: a funcionalidade mais incerta; pode virar uma versão simplificada.

## Ordem sugerida
1. Fase 2 (clicar/arrastar), dá o maior salto em "parecer viva"
2. Fase 4 (pausa), a funcionalidade com propósito
3. Fase 3 (janelas), a mais trabalhosa
4. Fase 5 (cara da Clarinha), a qualquer momento, assim que tiver fotos
5. Fases 6 e 7
