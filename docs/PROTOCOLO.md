# Protocolo do AULA F75 com cabo (USB 258a:010c)

Chip Sinowealth, fabricante "BY Tech". O canal de configuração fica na interface HID que declara o **Feature Report 0x06 de 520 bytes**. Abrir essa interface no macOS exige Monitoramento de Entrada, porque ela também tem as coleções de teclado.

## Pacote

```
[0] 0x06  [1] comando  [2] sub  [3] 0  [4] 1  [5] 0  [6..7] tamanho (LE)  [8..] dados (até 512)
```

Para ler, envia-se o pedido com SET_FEATURE, espera-se uns 25 ms e busca-se a resposta com GET_FEATURE. A resposta repete o cabeçalho. As escritas não têm confirmação: espera-se cerca de 0,4 s e lê-se de volta. Enquanto está ocupado, o firmware pode devolver um buffer zerado, então toda leitura é validada (assinatura `5A A5`) e repetida se falhar.

| Tabela | Ler | Gravar | Tamanho | Conferido neste teclado |
|---|---|---|---|---|
| Iluminação e ajustes | `0x84` | `0x04` | 128, termina em `5A A5` | leitura, escrita e leitura de volta |
| Mapa de teclas (sub = camada) | `0x83` | `0x03` (só camada 0) | 512, termina em `00 00 5A A5` | Caps→Esc→Caps, conferido |
| Cores por tecla | `0x86` | `0x06` | 378, planar: R[126] G[126] B[126] | arco-íris visto no teclado |
| Paletas dos efeitos | `0x8A` | `0x0A` | 512 (efeito n em n×21, 7 cores RGB; `5A A5` em 506) | leitura |

**Nunca** envie comandos fora dessa lista: `0x81`, `0x88`, `0x89`, `0x8B`, `0x8E`, `0x91` e `0x9D`–`0xA2` leem código do firmware, e os comandos de escrita equivalentes poderiam regravá-lo.

## Bloco de iluminação (128 bytes)

| Byte | Significado |
|---|---|
| 10 | efeito ativo (numeração do firmware) |
| 15 | trava do Win: 0 desligada, 1 ligada |
| 18 | barra branca ao lado do Esc: 0 desligada, 1 preencher, 2 respiração, 3 fixa |
| 19–21 | cor, brilho e velocidade da barra segundo o app oficial; sem efeito no F75 (testado: o byte 20 de 2 para 0 não mudou nada) |
| 24 | repouso em unidades de 30 s (0 = nunca) |
| 26 | botão giratório: 0 volume/mídia, 1 iluminação |
| 27 | sistema: 0 Windows, 1 Android, 2 Mac |
| 58 + 2·(efeito−1) | brilho 0–9 |
| 59 + 2·(efeito−1) | (velocidade 0–4) << 4 \| cor (0–6 paleta, 7 multicolor) |

Observado neste teclado:

- **Toda gravação pisca o teclado uma vez**, inclusive a da paleta sozinha. O app grava só o que mudou e junta os ajustes de brilho seguidos numa gravação só.
- A paleta aparece sozinha, sem reenviar o bloco de iluminação depois (o app oficial reenvia; isso só gera uma segunda piscada).
- O indicador de carga na barra ao lado do Esc é do firmware e não aparece na interface USB: não dá para desligar nem mudar a cor por software.
- No nível de brilho 1, as cores continuam acesas até cerca de 6–12% do valor cheio, caindo de forma gradual; é o que permite o brilho abaixo do mínimo.
| 126–127 | `5A A5` |

Efeitos: 1 fixo, 2 respiração, 3 espectro, 4 ondulação na linha, 5 gotas de chuva, 6 onda, 7 ondulação, 8 estrelas, 10 cobrinha, 11 fluxo, 12 reação ao toque, 13 onda do centro, 15 roda arco-íris, 16 cascata, 17 florescer, **32 por tecla** (mostra a tabela `0x06`).

## Mapa de teclas

Cada tecla ocupa 4 bytes, no índice da matriz (o mesmo índice das cores):

- `00 mods 00 uso`: tecla HID com modificadores (bits 01 ⌃, 02 ⇧, 04 ⌥, 08 ⌘; ×16 para o lado direito)
- `02 00 hi lo`: tecla de mídia (consumer)
- `03 modo vezes índice`: macro
- `07 …` e `08 …`: funções do firmware (camada Fn)
- `0D 00 00 00`: a tecla Fn

Neste teclado, o índice **53 é Fn** e o **59 é Ctrl direito**. O aula-f75-hub diz o contrário; vale o que a tabela do próprio teclado mostra.

## Fontes

- [SibteProf/keylux](https://github.com/SibteProf/keylux): `docs/PROTOCOL.md`, com o caminho por cabo verificado e o mapa de LEDs
- [bakiakyol/aula-f75-hub](https://github.com/bakiakyol/aula-f75-hub): `docs/protocol.md`, com a numeração dos efeitos, os bytes do bloco e as paletas
- [fried0onion/OpenAula-F75](https://github.com/fried0onion/OpenAula-F75): `docs/protocols/`, com o mapa de teclas, as macros e as ressalvas de segurança
- [TrueIG/AULA-F75-configurator](https://github.com/TrueIG/AULA-F75-configurator): os slots de efeito e o fluxo de leitura e escrita

## Bateria (sem fio, só leitura)

Pelo cabo não há pedido de bateria. Pelo Bluetooth (`3554:FA07`, nome "AULA-F75 5.0 KB") o macOS mostra um único dispositivo com a coleção de comandos `FF02/02`, relatório `0x13` de 20 bytes:

- Pedido: `13 4A 00 … 00 5D` (último byte = soma dos bytes 0–18).
- Resposta medida neste teclado: `13 4A 01 00 02 64 01 00 … C5`, ou seja, byte 5 = nível (`0x64` = 100%) e byte 6 = estado (`0x01` na bateria, `0x10` com energia externa).

O app envia **só** esse pedido de leitura pelo sem fio. Gravar por rádio já deixou outro F75 sem digitar até reinstalar o firmware (relato do OpenAula-F75), então o app não grava nada fora do cabo. O receptor 2.4 GHz (`3554:FA09`) usa o mesmo formato segundo as referências, mas não foi testado aqui.
