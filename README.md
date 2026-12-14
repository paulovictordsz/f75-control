# F75 Control

App de barra de menu para macOS que controla o teclado **AULA F75** conectado pelo cabo (USB `258a:010c`), sem o software oficial. Não inicia com o Mac: abra quando quiser usar.

## O que faz

| Aba | O que dá para mudar |
|---|---|
| **Iluminação** | 16 efeitos do firmware, brilho de 0% a 100% (abaixo do mínimo do teclado em cor fixa ou por tecla), velocidade (0–4), cor do efeito (7 cores + multicolor) e qualquer cor RGB no lugar de uma das 7 |
| **Padrões** | Pinta tecla por tecla (clique ou arraste), modelos prontos (cor única, gradiente, vertical, arco-íris, WASD, dois tons), salva padrões com nome, define um principal (estrela) e pode aplicá-lo sempre que o teclado conectar |
| **Teclas** | Remapeia qualquer tecla da camada base: letras, F1–F19, modificadores, mídia, atalhos do Mac (Spotlight, Mission Control, capturas de tela…). Bordas laranja mostram o que está diferente do original |
| **Bateria** | Porcentagem da bateria no topo do painel quando o teclado está no Bluetooth (só leitura; pelo cabo o teclado não informa o nível) |
| **Mac e sistema** | Modo Windows/Mac/Android, ordem de Mac nos modificadores (⌃ ⌥ ⌘), trava do Win/⌘, função do botão giratório, barra ao lado do Esc, tempo de repouso, backup e restauração |

Tudo é gravado no próprio teclado e continua valendo depois de desconectar.

## Instalar / atualizar

```bash
./scripts/build-app.sh
```

Instala em `~/Applications/F75 Control.app`. Na primeira vez o macOS pede **Monitoramento de Entrada** (Ajustes › Privacidade e Segurança): é o que permite abrir o canal de configuração do teclado. O app não lê o que você digita.

Para abrir o painel numa janela normal em vez da barra: `open "$HOME/Applications/F75 Control.app" --args --janela`.

## Segurança

- Na primeira conexão o app salva o estado original em `~/Library/Application Support/F75Control/backup-original.json`. **Mac e sistema › Restaurar estado original** volta tudo.
- Toda escrita é conferida lendo o teclado de volta.
- A tecla **Fn** e a **camada Fn** (atalhos de fábrica) nunca são alteradas.
- No bloco de iluminação, só os bytes de significado conhecido podem mudar; o resto é recusado.
- Nenhum comando fora da lista verificada é enviado (alguns comandos do chip leem/gravam firmware).

Backup feito antes de qualquer teste: [backup/f75-original.json](backup/f75-original.json).

## Linha de comando

`dist/f75` (gerado pelo script):

```bash
dist/f75 status
```

```bash
dist/f75 backup ~/Desktop/f75.json
```

```bash
dist/f75 restore ~/Desktop/f75.json
```

## Código

- `Sources/F75Kit` — protocolo e comunicação USB (IOKit HID)
- `Sources/F75Control` — app SwiftUI de barra de menu
- `Sources/f75` — ferramenta de linha de comando
- `scripts/make-icon.swift` — desenha o ícone (preto com o verde #D6FF91 do Studio Vizion) em `assets/icon-1024.png`; apague esse PNG e rode o build para regerar
- [docs/PROTOCOLO.md](docs/PROTOCOLO.md) — o protocolo e de onde veio cada informação

## Licença

MIT — veja [LICENSE](LICENSE). Projeto não oficial, sem vínculo com a AULA.
