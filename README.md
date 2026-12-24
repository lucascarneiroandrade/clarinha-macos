# Clarinha

Essa é a Clarinha, minha gata, em versão pixel art morando na tela do Mac.
Tem versão para Windows também: [clarinha-windows](https://github.com/lucascarneiroandrade/clarinha-windows).

Ela fica andando pelo chão da tela e em cima das janelas abertas. De vez em quando senta, se lambe,
se espreguiça, tira um cochilo ou deita de barriga pra cima. Se tiver uma janela alta, ela sobe
(às vezes pegando impulso na borda do monitor). Também cisma com o cursor e vai atrás dele.

Clicando nela, ela ronrona. Dá pra pegar e arrastar pra outro lugar também. Se eu fico uns 3 minutos
sem mexer no computador, ela deita e dorme até eu voltar.

Tem umas coisas aleatórias: às vezes aparece uma caneca na beirada de uma janela e ela vai lá
derrubar, olhando pra mim antes, claro. Às vezes aparece um pote de petisco ou de água no chão.
Tudo isso dá pra forçar pelo menu do ícone 🐱 na barra de cima, além de mudar o tamanho dela,
desligar o som do ronrono e deixar abrindo junto com o Mac.

Quando tem jogo ou vídeo em tela cheia, ela some e volta depois.

## Baixar

O app pronto está em [Releases](https://github.com/lucascarneiroandrade/clarinha-macos/releases): baixe o zip e arraste
o Clarinha.app para Aplicativos. Na primeira vez o macOS bloqueia, porque o app não é assinado pela Apple: depois de
tentar abrir, vá em Ajustes do Sistema → Privacidade e Segurança → Abrir Mesmo Assim.

## Como compilar

Precisa de macOS 13+ e das Command Line Tools (`xcode-select --install`). Não precisa do Xcode.

```bash
swift build
.build/debug/Clarinha
```

Para gerar o app e instalar em /Applications:

```bash
tools/make_app.sh --instalar
```

## Desenhos

As folhas de sprites ficam em `assets/gemini/` (geradas no Gemini).
O `tools/import_art.py` recorta, reduz e transforma tudo em `Sources/Clarinha/ArtSprites.swift`.
Precisa de Pillow e numpy:

```bash
python3 tools/import_art.py
```

A maior parte da lógica está em `Sources/Clarinha/Cat.swift`. O `PLANO.md` tem o que foi feito em cada fase.
