--[[
	Config (ModuleScript) — fica em ReplicatedStorage
	Todos os números do jogo moram aqui, para balancear sem mexer na lógica.
	Os tempos estão CURTOS para testar. Depois a gente ajusta.
]]

local Config = {}

-- Economia inicial
Config.MOEDAS_INICIAIS = 30
Config.SEMENTES_INICIAIS = { Cenoura = 5 }

-- Terreno: grade GRADE x GRADE de canteiros
Config.GRADE = 6
Config.TAMANHO_CANTEIRO = 6 -- em studs
Config.AREA_INICIAL = { min = 2, max = 4 } -- canteiros 2..4 x 2..4 já vêm liberados (3x3)
Config.PRECO_TERRENO_BASE = 50
Config.PRECO_TERRENO_AUMENTO = 25 -- cada terreno comprado deixa o próximo mais caro

-- Colheita
Config.CHANCE_COLHEITA_DUPLA = 0.2

-- Segurança: distância máxima (studs) para comprar na loja
Config.DISTANCIA_MAXIMA_LOJA = 20

-- Culturas, em ordem de desbloqueio
-- tempo = segundos de crescimento depois de regar
Config.CULTURAS = {
	{ id = "Cenoura", nome = "Cenoura", icone = "🥕", nivel = 1, precoSemente = 5, precoVenda = 12, tempo = 30, xp = 2, cor = Color3.fromRGB(255, 140, 0) },
	{ id = "Trigo", nome = "Trigo", icone = "🌾", nivel = 1, precoSemente = 8, precoVenda = 18, tempo = 45, xp = 3, cor = Color3.fromRGB(230, 200, 90) },
	{ id = "Batata", nome = "Batata", icone = "🥔", nivel = 2, precoSemente = 12, precoVenda = 28, tempo = 60, xp = 4, cor = Color3.fromRGB(190, 150, 100) },
	{ id = "Tomate", nome = "Tomate", icone = "🍅", nivel = 3, precoSemente = 20, precoVenda = 45, tempo = 90, xp = 6, cor = Color3.fromRGB(220, 50, 40) },
	{ id = "Milho", nome = "Milho", icone = "🌽", nivel = 4, precoSemente = 30, precoVenda = 70, tempo = 120, xp = 8, cor = Color3.fromRGB(250, 210, 40) },
	{ id = "Morango", nome = "Morango", icone = "🍓", nivel = 5, precoSemente = 45, precoVenda = 110, tempo = 180, xp = 12, cor = Color3.fromRGB(230, 40, 70) },
	{ id = "Abobora", nome = "Abóbora", icone = "🎃", nivel = 7, precoSemente = 80, precoVenda = 200, tempo = 300, xp = 20, cor = Color3.fromRGB(235, 110, 20) },
}

Config.CULTURA_POR_ID = {}
for ordem, cultura in ipairs(Config.CULTURAS) do
	cultura.ordem = ordem
	Config.CULTURA_POR_ID[cultura.id] = cultura
end

-- Níveis
function Config.XpParaProximoNivel(nivel)
	return math.floor(20 * nivel ^ 1.5)
end

-- Recebe o XP total e devolve: nível, xp dentro do nível, xp necessário para o próximo
function Config.CalcularNivel(xpTotal)
	local nivel = 1
	local resto = xpTotal
	while resto >= Config.XpParaProximoNivel(nivel) do
		resto -= Config.XpParaProximoNivel(nivel)
		nivel += 1
	end
	return nivel, resto, Config.XpParaProximoNivel(nivel)
end

function Config.PrecoTerreno(terrenosComprados)
	return Config.PRECO_TERRENO_BASE + Config.PRECO_TERRENO_AUMENTO * terrenosComprados
end

function Config.FormatarTempo(segundos)
	segundos = math.max(0, math.ceil(segundos))
	local horas = math.floor(segundos / 3600)
	local minutos = math.floor((segundos % 3600) / 60)
	local seg = segundos % 60
	if horas > 0 then
		return string.format("%d:%02d:%02d", horas, minutos, seg)
	end
	return string.format("%d:%02d", minutos, seg)
end

return Config
