DROP VIEW IF EXISTS vw_cronograma_partidas CASCADE;
DROP VIEW IF EXISTS vw_painel_principal CASCADE;
DROP FUNCTION IF EXISTS fn_buscar_jogadores(VARCHAR) CASCADE;
DROP TRIGGER IF EXISTS trg_validar_partida ON partidas CASCADE;
DROP FUNCTION IF EXISTS fn_validar_e_registrar_partida() CASCADE;
DROP TABLE IF EXISTS historico_partidas CASCADE;
DROP TABLE IF EXISTS partidas CASCADE;
DROP TABLE IF EXISTS modalidades CASCADE;
DROP TABLE IF EXISTS jogadores CASCADE;


CREATE TABLE jogadores (
    id_jogador SERIAL PRIMARY KEY,
    nickname VARCHAR(50) NOT NULL UNIQUE,
    email VARCHAR(100) NOT NULL UNIQUE,
    senha VARCHAR(100) NOT NULL,
    status_conta VARCHAR(20) NOT NULL DEFAULT 'ATIVO'
        CHECK (status_conta IN ('ATIVO', 'INATIVO', 'BANIDO')),
    data_cadastro TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE modalidades (
    id_modalidade SERIAL PRIMARY KEY,
    nome VARCHAR(50) NOT NULL UNIQUE,
    categoria VARCHAR(30) NOT NULL 
        CHECK (categoria IN ('FPS', 'MOBA', 'Battle Royale', 'Esportes', 'Luta')),
    qtd_jogadores_time INT NOT NULL CHECK (qtd_jogadores_time > 0)
);

CREATE TABLE partidas (
    id_partida SERIAL PRIMARY KEY,
    titulo VARCHAR(100) NOT NULL,
    data_agendamento TIMESTAMP NOT NULL,
    status_disputa VARCHAR(20) NOT NULL DEFAULT 'AGENDADA'
        CHECK (status_disputa IN ('AGENDADA', 'EM_ANDAMENTO', 'FINALIZADA', 'CANCELADA')),
    data_criacao TIMESTAMP, 
    id_jogador INT NOT NULL,
    id_modalidade INT NOT NULL,
    CONSTRAINT fk_partida_jogador FOREIGN KEY (id_jogador) 
        REFERENCES jogadores(id_jogador) ON DELETE RESTRICT,
    CONSTRAINT fk_partida_modalidade FOREIGN KEY (id_modalidade) 
        REFERENCES modalidades(id_modalidade) ON DELETE RESTRICT
);

CREATE TABLE historico_partidas (
    id_historico SERIAL PRIMARY KEY,
    id_partida INT NOT NULL,
    acao VARCHAR(50) NOT NULL,
    detalhes TEXT NOT NULL,
    data_registro TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_historico_partida FOREIGN KEY (id_partida) 
        REFERENCES partidas(id_partida) ON DELETE CASCADE
);



CREATE OR REPLACE FUNCTION fn_validar_e_registrar_partida()
RETURNS TRIGGER AS $$
DECLARE
    v_status_jogador VARCHAR(20);
    v_nickname VARCHAR(50);
BEGIN
    
    SELECT status_conta, nickname 
    INTO v_status_jogador, v_nickname
    FROM jogadores 
    WHERE id_jogador = NEW.id_jogador;

   
    IF v_status_jogador IS NULL THEN
        RAISE EXCEPTION 'Erro de Integridade: Jogador ID % não encontrado.', NEW.id_jogador;
    ELSIF v_status_jogador <> 'ATIVO' THEN
        RAISE EXCEPTION 'Operação Negada: O jogador "%" está com status (%) e não pode criar/vincular partidas.', v_nickname, v_status_jogador;
    END IF;


    NEW.data_criacao := CURRENT_TIMESTAMP;


    IF NEW.id_partida IS NULL THEN
        NEW.id_partida := nextval(pg_get_serial_sequence('partidas', 'id_partida'));
    END IF;

    INSERT INTO historico_partidas (id_partida, acao, detalhes, data_registro)
    VALUES (
        NEW.id_partida, 
        'CRIACAO_PARTIDA', 
        'Partida "' || NEW.titulo || '" agendada pelo jogador ativo: ' || v_nickname,
        CURRENT_TIMESTAMP
    );

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP FUNCTION IF EXISTS fn_validar_e_registrar_partida() CASCADE;


CREATE OR REPLACE FUNCTION fn_validar_partida_before()
RETURNS TRIGGER AS $$
DECLARE
    v_status_jogador VARCHAR(20);
    v_nickname VARCHAR(50);
BEGIN
    SELECT status_conta, nickname 
    INTO v_status_jogador, v_nickname
    FROM jogadores 
    WHERE id_jogador = NEW.id_jogador;

    IF v_status_jogador IS NULL OR v_status_jogador <> 'ATIVO' THEN
        RAISE EXCEPTION 'Operação Bloqueada: Partidas só podem ser vinculadas a jogadores ATIVOS. Status atual: %', COALESCE(v_status_jogador, 'INEXISTENTE');
    END IF;

   
    NEW.data_criacao := CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;


CREATE OR REPLACE FUNCTION fn_log_partida_after()
RETURNS TRIGGER AS $$
DECLARE
    v_nickname VARCHAR(50);
BEGIN
    SELECT nickname INTO v_nickname FROM jogadores WHERE id_jogador = NEW.id_jogador;

    INSERT INTO historico_partidas (id_partida, acao, detalhes)
    VALUES (
        NEW.id_partida,
        'AGENDAMENTO_INICIAL',
        'Partida "' || NEW.titulo || '" criada e validada para o jogador ' || v_nickname || '.'
    );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;


CREATE TRIGGER trg_validar_partida
BEFORE INSERT ON partidas
FOR EACH ROW
EXECUTE FUNCTION fn_validar_partida_before();


CREATE TRIGGER trg_registrar_historico_partida
AFTER INSERT ON partidas
FOR EACH ROW
EXECUTE FUNCTION fn_log_partida_after();



INSERT INTO jogadores (nickname, email, senha, status_conta) VALUES
('Fallen_BR', 'fallen@esports.com.br', 'senha123', 'ATIVO'),
('Aspas_Zera', 'aspas@valorant.com.br', 'loud2026', 'ATIVO'),
('Kami_Mid', 'kami@pain.com.br', 'midlaner99', 'ATIVO'),
('Toxic_Player', 'toxic@banido.com', '123456', 'BANIDO');


INSERT INTO modalidades (nome, categoria, qtd_jogadores_time) VALUES
('Counter-Strike 2', 'FPS', 5),
('League of Legends', 'MOBA', 5),
('EA Sports FC 26', 'Esportes', 1);


INSERT INTO partidas (titulo, data_agendamento, status_disputa, id_jogador, id_modalidade) VALUES
('Final Major São Paulo - Imperial vs FURIA', CURRENT_TIMESTAMP + INTERVAL '5 days', 'AGENDADA', 1, 1),
('Semifinal CBLOL - LOUD vs paiN', CURRENT_TIMESTAMP + INTERVAL '2 days', 'AGENDADA', 3, 2),
('Desafio Showmatch Valorant', CURRENT_TIMESTAMP + INTERVAL '12 days', 'AGENDADA', 2, 1);



CREATE OR REPLACE VIEW vw_painel_principal AS
SELECT 
    j.nickname AS nickname_jogador,
    p.titulo AS titulo_partida,
    m.categoria AS modalidade_categoria,
    p.data_agendamento AS data_partida,
    p.status_disputa AS status_disputa
FROM partidas p
INNER JOIN jogadores j ON p.id_jogador = j.id_jogador
INNER JOIN modalidades m ON p.id_modalidade = m.id_modalidade;


CREATE OR REPLACE VIEW vw_cronograma_partidas AS
SELECT 
    p.id_partida,
    p.titulo AS partida,
    p.data_agendamento,
    p.status_disputa AS status_partida,
    
    GREATEST(0, EXTRACT(DAY FROM (p.data_agendamento - CURRENT_TIMESTAMP))::INT) AS dias_restantes,
    j.nickname AS jogador_responsavel
FROM partidas p
INNER JOIN jogadores j ON p.id_jogador = j.id_jogador
ORDER BY p.data_agendamento ASC;


CREATE OR REPLACE FUNCTION fn_buscar_jogadores(p_termo VARCHAR)
RETURNS TABLE (
    id_jogador INT,
    nickname VARCHAR,
    email VARCHAR,
    status_conta VARCHAR,
    data_cadastro TIMESTAMP
) AS $$
BEGIN
    RETURN QUERY
    SELECT 
        j.id_jogador,
        j.nickname,
        j.email,
        j.status_conta,
        j.data_cadastro
    FROM jogadores j
    WHERE j.nickname ILIKE '%' || p_termo || '%'
       OR j.email ILIKE '%' || p_termo || '%';
END;
$$ LANGUAGE plpgsql;


SELECT * FROM vw_painel_principal;


SELECT * FROM vw_cronograma_partidas;
