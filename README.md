# 🌾 Fazenda — jogo de fazenda para Roblox

Etapa 1: **o ciclo principal**. Arar → plantar → regar → esperar → colher → vender → comprar sementes e terrenos → subir de nível.

## O que já funciona

- **6 fazendas por servidor.** Cada jogador ganha a sua ao entrar e já nasce nela.
- **Terreno 6x6.** Começa com 3x3 liberado. O resto se compra canteiro por canteiro, e cada um fica mais caro.
- **Ciclo real de cultivo:** grama → arar → plantar → **regar** (a planta só cresce depois da água) → 4 estágios visuais → colher.
- **Cresce offline.** O tempo é salvo, então a plantação continua crescendo com você fora do jogo.
- **7 culturas** (Cenoura, Trigo, Batata, Tomate, Milho, Morango, Abóbora), liberadas por nível.
- **XP e níveis**, com aviso de "nova semente na loja".
- **20% de chance de colheita dupla.**
- **Loja de Sementes** (janela com compra de 1x ou 5x) e **Barraca de Venda** (vende tudo).
- **Interface completa:** moedas, nível com barra de XP, celeiro, barra de sementes (clique ou teclas 1–9) e avisos na tela. Funciona no celular.
- **Salvamento seguro:** tenta de novo quando falha, não apaga o progresso se o carregamento der erro, salva sozinho a cada 2 minutos e quando o servidor fecha.
- **Anti-trapaça básico:** toda moeda é calculada no servidor, e o servidor confere distância, nível e quantidade.

## Como colocar no Roblox Studio (copiar e colar)

1. Abra o Roblox Studio e crie um jogo novo com o modelo **Baseplate**.
2. Crie estes 4 scripts. **O nome e o tipo precisam ser exatamente estes:**

| Onde criar (no Explorer) | Tipo | Nome | Copie o conteúdo de |
|---|---|---|---|
| `ReplicatedStorage` | **ModuleScript** | `Config` | `src/shared/Config.lua` |
| `ServerScriptService` | **ModuleScript** | `DataService` | `src/server/DataService.lua` |
| `ServerScriptService` | **Script** | `Fazenda` | `src/server/Fazenda.server.lua` |
| `StarterPlayer > StarterPlayerScripts` | **LocalScript** | `Interface` | `src/client/Interface.client.lua` |

   Para criar: passe o mouse no serviço, clique no **+** e escolha o tipo. Para renomear, aperte F2.

3. **Para salvar o progresso:** publique o jogo (File → Publish to Roblox). Depois, em **Game Settings → Security**, ative **Enable Studio Access to API Services**. Sem isso, o jogo funciona, mas avisa que o progresso não será salvo.
4. Em **Game Settings → Basic Info** (ou Places), coloque **Max Players = 6** (uma fazenda por jogador).
5. Aperte **Play**.

### Ou com Rojo (para quem programa)

O projeto já tem `default.project.json`. Rode `rojo serve` e conecte pelo plugin do Rojo no Studio.

## Como jogar

- Chegue perto de um canteiro e aperte **E** (no celular, toque no botão que aparece).
- O botão muda conforme o canteiro: **Comprar terreno / Arar / Plantar / Regar / Ver tempo / Colher**.
- Escolha qual semente plantar na barra de baixo (clique ou teclas 1–9).
- A **Loja de Sementes** (telhado vermelho) e a **Venda da Colheita** (telhado azul) ficam no meio do mapa.

## Onde ajustar o jogo

Preços, tempos, XP, chance de colheita dupla e tamanho do terreno ficam todos em `Config`. Os tempos estão **curtos de propósito** (30 s a 5 min) para facilitar os testes.

## Estrutura

```
src/
  shared/Config.lua             -> números e culturas (cliente e servidor leem)
  server/DataService.lua        -> carregar e salvar progresso
  server/Fazenda.server.lua     -> mapa + toda a lógica da fazenda
  client/Interface.client.lua   -> interface do jogador
```

O roteiro do que vem depois está em [ROADMAP.md](ROADMAP.md).
