# FLX4 Check

[English](README.md) · **Português**

![Teste completo de uma DDJ-FLX4: cada controle acende em verde na tela quando responde](docs/demo-pt.webp)

Um app gratuito para Mac que testa todos os botões, knobs, sliders e jogs da DDJ-FLX4. Use ao comprar uma usada, depois de derrubar líquido ou quando algum controle começar a falhar.

A tela mostra a controladora com tudo na posição real. Cada controle fica verde quando responde e laranja quando algo parece errado.

## O que ele encontra

| Problema | Como o app percebe |
|---|---|
| Controle morto | Não manda nenhum sinal |
| Knob ou slider que não vai até o fim | Não chega ao mínimo ou ao máximo |
| Knob ou slider sujo ou gasto | O valor salta ou oscila enquanto você mexe |
| Botão com clique duplo | Dispara de novo menos de 30 ms depois de solto |
| Botão preso | Fica ligado por mais de 8 segundos |
| Curto, comum depois de derrubar líquido | Dois botões disparam juntos várias vezes, ou um controle dispara sem ninguém tocar |
| Sensor de toque do jog falhando | Solta e volta com a sua mão em cima |
| Cabo USB ruim | O app conta cada queda da conexão |

Um controle laranja é motivo para testar de novo, não prova de defeito. Clique nele na tela para refazer só aquele teste.

## Instalar

1. Baixe o [FLX4-Check.dmg](https://github.com/seupedro/flx4-check/releases/latest/download/FLX4-Check.dmg) e abra.
2. Arraste o **FLX4 Check** para **Applications** (Aplicativos).
3. Abra o app. Na primeira vez, o macOS avisa que não conseguiu verificá-lo. Clique em **OK**, e não em **Mover para o Lixo**.
4. Vá em **Ajustes do Sistema → Privacidade e Segurança**, role para baixo e clique em **Abrir Mesmo Assim** ao lado de FLX4 Check. É só uma vez.

O aviso aparece porque o app não é notarizado pela Apple, o que exige uma conta paga de desenvolvedor. O código completo está neste repositório, e você pode compilar o app por conta própria.

Você precisa do macOS 13 ou mais novo, com Apple silicon ou Intel.

### Compilar do código

Só precisa das ferramentas de linha de comando da Apple (`xcode-select --install`), e o app compilado no seu próprio Mac abre sem o aviso.

```sh
git clone https://github.com/seupedro/flx4-check.git
cd flx4-check
./build.sh
open "build/FLX4 Check.app"
```

## Fazer o teste

1. **Feche o rekordbox.** Com ele aberto, apertar os pads pode criar ou apagar hot cues das suas músicas. O app pede para você fechar.
2. **Centralize os knobs, os sliders de tempo e o crossfader.** O controle mostra "?" até você mexer nele, porque a FLX4 só informa a posição quando ela muda.
3. **Tire as mãos por 10 segundos.** É assim que o app descobre controles que disparam sozinhos.
4. **Mexa em tudo.** Aperte cada botão, leve cada knob e slider devagar de uma ponta à outra e gire os dois jogs por cima e pela lateral.
5. **Clique em Terminei.** Abre um relatório com o resultado dos 77 controles.

![Etapa de centralizar: os ponteiros mostram a distância de cada knob até o meio](docs/center-pt.webp)

## O que ele não consegue verificar

- **Luzes:** o app acende os botões, mas é você quem precisa ver se algum ficou apagado.
- **Som:** ele toca um tom em cada canal do master e do fone, e você precisa ouvir.
- **Microfone:** a entrada de microfone e o knob de volume dela não são testados.

## Bom saber

- O app funciona sem internet e não envia nada para lugar nenhum. O último relatório e o registro MIDI ficam em `~/Library/Application Support/flx4-check`.
- Abre em português ou inglês, conforme o idioma do Mac. Dá para trocar no menu **Idioma** (**Language**, se estiver em inglês).
- Foi testado com uma DDJ-FLX4, no macOS 15 com Apple silicon. A versão para Intel passa no autoteste, mas ainda não foi usada em um Mac Intel de verdade. Se a sua se comportar diferente, [abra uma issue](https://github.com/seupedro/flx4-check/issues) e anexe o relatório.

## Contribuir

É Swift e AppKit puros, sem dependências. O código e os comentários estão em português; issues e pull requests são bem-vindos nos dois idiomas. Rode o autoteste antes de enviar uma mudança. Ele não precisa da controladora:

```sh
"build/FLX4 Check.app/Contents/MacOS/flx4-check" --autoteste
```

## Créditos

A posição dos controles foi medida no esquema do [manual do Mixxx](https://manual.mixxx.org/2.5/en/hardware/controllers/pioneer_ddj_flx4), e o desenho foi feito do zero. As mensagens MIDI foram conferidas com o mapa que vem no rekordbox e com uma controladora real.

Este é um projeto independente, sem vínculo com a AlphaTheta ou a Pioneer DJ e sem o aval delas. DDJ-FLX4 e rekordbox são marcas dos seus donos.

[Licença MIT](LICENSE)
