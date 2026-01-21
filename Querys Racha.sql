/*
Clasificar la información por niveles de deuda, así (ver hoja historia):
N0: Saldo >= 0 y < 300,000.
N1: Saldo >= 300,000 y < 1,000,000.
N2: Saldo >= 1,000,000 y < 3,000,000.
N3: Saldo >= 3,000,000 y < 5,000,000.
N4: Saldo >= 5,000,000.
*/

SELECT 
    identificacion, 
    corte_mes, 
    saldo,
    CASE 
        WHEN saldo >= 0 AND saldo < 300000 THEN 'N0'
        WHEN saldo >= 300000 AND saldo < 1000000 THEN 'N1'
        WHEN saldo >= 1000000 AND saldo < 3000000 THEN 'N2'
        WHEN saldo >= 3000000 AND saldo < 5000000 THEN 'N3'
        WHEN saldo >= 5000000 THEN 'N4'
        ELSE 'Sin Clasificar' -- Por si existen saldos negativos o nulos
    END AS nivel_deuda
FROM rachas

/*
Si un cliente no aparece en un mes específico (después de su primera aparición), se considera que su
saldo es N0, excepto si el corte de mes es superior a su fecha de retiro (ver hoja retiros)
*/
rachas
WITH RECURSIVE Calendario AS (
    -- 1. Definimos el rango fijo de años 2023 y 2024
    SELECT CAST('2023-01-01' AS DATE) AS mes
    UNION ALL
    SELECT DATE_ADD(mes, INTERVAL 1 MONTH)
    FROM Calendario
    WHERE mes < '2024-12-01'
),
ClientesInfo AS (
    -- 2. Identificamos a cada cliente y su primera fecha de registro
    SELECT 
        identificacion, 
        MIN(corte_mes) AS primera_fecha
    FROM rachas
    GROUP BY identificacion
),
MallaPersonalizada AS (
    -- 3. Creamos la malla solo desde la primera fecha de cada cliente
    SELECT 
        c.identificacion, 
        cal.mes AS corte_mes
    FROM ClientesInfo c
    INNER JOIN Calendario cal ON cal.mes >= c.primera_fecha
)
-- 4. Unión final con la tabla original y aplicación de la lógica de negocio
SELECT 
    mp.identificacion,
    mp.corte_mes,
    DATE_FORMAT(mp.corte_mes, '%Y-%m') AS mes_anio,
    COALESCE(r.saldo, 0) AS saldo,
    CASE 
        -- Si existe saldo real, clasificamos N0-N4
        WHEN r.saldo IS NOT NULL THEN 
            CASE 
                WHEN r.saldo < 300000 THEN 'N0'
                WHEN r.saldo < 1000000 THEN 'N1'
                WHEN r.saldo < 3000000 THEN 'N2'
                WHEN r.saldo < 5000000 THEN 'N3'
                ELSE 'N4'
            END
        -- EXCEPCIÓN: Si no hay registro pero ya se retiró
        WHEN ret.fecha_retiro IS NOT NULL AND mp.corte_mes > ret.fecha_retiro THEN 'Retirado'
        -- Por defecto: Si no hay saldo y no se ha retirado, es N0
        ELSE 'N0'
    END AS clasificacion_final
FROM MallaPersonalizada mp
LEFT JOIN rachas r ON mp.identificacion = r.identificacion AND mp.corte_mes = r.corte_mes
LEFT JOIN retiros ret ON mp.identificacion = ret.identificacion
ORDER BY mp.identificacion, mp.corte_mes;

/*
Generar una consulta (o conjunto de consultas) que:
Permita realizar todo el ejercicio con base en una fecha específica (fecha_base), es decir, como si
estuviera "parado" en una fecha que no necesariamente es el día de hoy
*/

-- Definimos la fecha de corte que queremos consultar
SET @fecha_consulta = '2024-10-31'; 

SELECT 
    c.identificacion,
    @fecha_consulta AS fecha_evaluada,
    COALESCE(r.saldo, 0) AS saldo_al_corte,
    CASE 
        -- 1. Si existe un registro exacto en esa fecha, aplicamos niveles N0-N4
        WHEN r.saldo IS NOT NULL THEN 
            CASE 
                WHEN r.saldo < 300000 THEN 'N0'
                WHEN r.saldo < 1000000 THEN 'N1'
                WHEN r.saldo < 3000000 THEN 'N2'
                WHEN r.saldo < 5000000 THEN 'N3'
                ELSE 'N4'
            END
        
        -- 2. EXCEPCIÓN: Si la fecha de consulta es posterior a su retiro
        WHEN ret.fecha_retiro IS NOT NULL AND @fecha_consulta > ret.fecha_retiro THEN 'Retirado'
        
        -- 3. Si no hay registro pero la fecha es posterior a su primera aparición, es N0
        ELSE 'N0'
    END AS nivel_deuda_on_demand

FROM (
    -- Obtenemos todos los clientes cuya primera aparición fue antes o en la fecha consultada
    SELECT identificacion, MIN(corte_mes) as primera_fecha
    FROM rachas
    GROUP BY identificacion
    HAVING primera_fecha <= @fecha_consulta
) c
LEFT JOIN rachas r ON c.identificacion = r.identificacion AND r.corte_mes = @fecha_consulta
LEFT JOIN retiros ret ON c.identificacion = ret.identificacion
ORDER BY nivel_deuda_on_demand DESC, saldo_al_corte DESC;


-- * Identificar los meses consecutivos (racha) de un cliente dentro de un nivel de saldo.

WITH RECURSIVE Calendario AS (
    -- Generamos el primer día de cada mes para 2023 y 2024
    SELECT CAST('2023-01-01' AS DATE) AS mes
    UNION ALL
    SELECT DATE_ADD(mes, INTERVAL 1 MONTH)
    FROM Calendario
    WHERE mes < '2024-12-01'
),
RachasBase AS (
    -- Normalizamos el datetime al primer día del mes para poder cruzarlo con el calendario
    SELECT 
        identificacion,
        saldo,
        DATE_FORMAT(corte_mes, '%Y-%m-01') as mes_inicio
    FROM rachas
),
MallaActividad AS (
    -- Creamos la línea de tiempo para cada cliente desde su primera aparición
    SELECT 
        c.identificacion,
        cal.mes AS corte_mes,
        CASE WHEN rb.saldo > 0 THEN 1 ELSE 0 END as tiene_saldo
    FROM (
        SELECT identificacion, MIN(DATE_FORMAT(corte_mes, '%Y-%m-01')) as primera_fecha 
        FROM rachas 
        GROUP BY identificacion
    ) c
    CROSS JOIN Calendario cal 
    LEFT JOIN RachasBase rb ON c.identificacion = rb.identificacion 
        AND cal.mes = rb.mes_inicio
    WHERE cal.mes >= c.primera_fecha
),
DeteccionGrupos AS (
    -- Algoritmo de Islas: Identifica bloques consecutivos de 'tiene_saldo = 1'
    SELECT 
        *,
        ROW_NUMBER() OVER(PARTITION BY identificacion ORDER BY corte_mes) - 
        ROW_NUMBER() OVER(PARTITION BY identificacion, tiene_saldo ORDER BY corte_mes) as racha_id
    FROM MallaActividad
),
CalculoBloques AS (
    -- Contamos la duración de cada bloque donde hubo saldo
    SELECT 
        identificacion,
        COUNT(*) as meses_seguidos
    FROM DeteccionGrupos
    WHERE tiene_saldo = 1
    GROUP BY identificacion, racha_id
)
-- Resultado Final: La racha más larga de cada cliente
SELECT 
    identificacion,
    MAX(meses_seguidos) as racha_maxima_con_saldo
FROM CalculoBloques
GROUP BY identificacion
ORDER BY racha_maxima_con_saldo DESC;

-- Seleccionar aquellas rachas que sean mayores o iguales a un número específico n.

-- 1. Definimos tus variables por demanda
SET @n_meses = 5;            -- El número 'n' de meses mínimos de racha
SET @fecha_corte = '2024-12-01'; -- Opcional: Para limitar hasta qué fecha evaluar

SET SESSION cte_max_recursion_depth = 5000;

WITH RECURSIVE Calendario AS (
    SELECT CAST('2023-01-01' AS DATE) AS mes
    UNION ALL
    SELECT DATE_ADD(mes, INTERVAL 1 MONTH)
    FROM Calendario
    WHERE mes < '2024-12-01'
),
MallaActividad AS (
    SELECT 
        c.identificacion,
        cal.mes AS corte_mes,
        CASE WHEN r.saldo > 0 THEN 1 ELSE 0 END as tiene_saldo
    FROM (
        SELECT identificacion, MIN(DATE_FORMAT(corte_mes, '%Y-%m-01')) as primera_fecha 
        FROM rachas 
        GROUP BY identificacion
    ) c
    CROSS JOIN Calendario cal 
    LEFT JOIN (
        SELECT identificacion, saldo, DATE_FORMAT(corte_mes, '%Y-%m-01') as mes_inicio 
        FROM rachas
    ) r ON c.identificacion = r.identificacion AND cal.mes = r.mes_inicio
    WHERE cal.mes >= c.primera_fecha
),
DeteccionGrupos AS (
    SELECT 
        *,
        ROW_NUMBER() OVER(PARTITION BY identificacion ORDER BY corte_mes) - 
        ROW_NUMBER() OVER(PARTITION BY identificacion, tiene_saldo ORDER BY corte_mes) as racha_id
    FROM MallaActividad
),
RachasCalculadas AS (
    -- Calculamos todas las rachas de todos los clientes
    SELECT 
        identificacion,
        tiene_saldo,
        MIN(corte_mes) as desde,
        MAX(corte_mes) as hasta,
        COUNT(*) as duracion
    FROM DeteccionGrupos
    WHERE tiene_saldo = 1
    GROUP BY identificacion, racha_id
)
-- 2. Filtro por demanda: Seleccionamos solo las que cumplen con 'n'
SELECT 
    identificacion,
    desde as fecha_inicio_racha,
    hasta as fecha_fin_racha,
    duracion as meses_consecutivos
FROM RachasCalculadas
WHERE duracion >= @n_meses
ORDER BY duracion DESC, identificacion;

-- Si un cliente tiene más de una racha que cumpla con lo anterior, se debe seleccionar la racha más larga



-- 1. Definir el umbral mínimo por demanda
SET @n_meses = 3; 

WITH RECURSIVE Calendario AS (
    SELECT CAST('2023-01-01' AS DATE) AS mes
    UNION ALL
    SELECT DATE_ADD(mes, INTERVAL 1 MONTH)
    FROM Calendario
    WHERE mes < '2024-12-01'
),
MallaActividad AS (
    SELECT 
        c.identificacion,
        cal.mes AS corte_mes,
        CASE WHEN r.saldo > 0 THEN 1 ELSE 0 END as tiene_saldo
    FROM (
        SELECT identificacion, MIN(DATE_FORMAT(corte_mes, '%Y-%m-01')) as primera_fecha 
        FROM rachas 
        GROUP BY identificacion
    ) c
    CROSS JOIN Calendario cal 
    LEFT JOIN (
        SELECT identificacion, saldo, DATE_FORMAT(corte_mes, '%Y-%m-01') as mes_inicio 
        FROM rachas
    ) r ON c.identificacion = r.identificacion AND cal.mes = r.mes_inicio
    WHERE cal.mes >= c.primera_fecha
),
DeteccionGrupos AS (
    SELECT 
        *,
        ROW_NUMBER() OVER(PARTITION BY identificacion ORDER BY corte_mes) - 
        ROW_NUMBER() OVER(PARTITION BY identificacion, tiene_saldo ORDER BY corte_mes) as racha_id
    FROM MallaActividad
),
ListaRachasCumplen AS (
    -- Filtramos las rachas que tienen al menos 'n' meses
    SELECT 
        identificacion,
        MIN(corte_mes) as fecha_inicio_racha,
        MAX(corte_mes) as fecha_fin_racha,
        COUNT(*) as meses_consecutivos
    FROM DeteccionGrupos
    WHERE tiene_saldo = 1
    GROUP BY identificacion, racha_id
    HAVING COUNT(*) >= @n_meses
),
RankingRachas AS (
    -- Rankeamos las rachas de cada cliente de mayor a menor duración
    SELECT 
        *,
        ROW_NUMBER() OVER(PARTITION BY identificacion ORDER BY meses_consecutivos DESC, fecha_inicio_racha ASC) as ranking
    FROM ListaRachasCumplen
)
-- 2. Resultado Final: Solo la racha #1 (la más larga) de cada cliente
SELECT 
    identificacion,
    fecha_inicio_racha,
    fecha_fin_racha,
    meses_consecutivos
FROM RankingRachas
WHERE ranking = 1
ORDER BY meses_consecutivos DESC;

/*
Si aún así se sigue presentando más de una racha, se selecciona aquella cuyo término sea más reciente
(fecha más próxima y menor o igual a la fecha_base).

*/

-- 1. Parámetros de consulta
SET @n_meses = 3; 
SET @fecha_base = '2024-12-31'; 

WITH RECURSIVE Calendario AS (
    SELECT CAST('2023-01-01' AS DATE) AS mes
    UNION ALL
    SELECT DATE_ADD(mes, INTERVAL 1 MONTH)
    FROM Calendario
    WHERE mes < DATE_FORMAT(@fecha_base, '%Y-%m-01')
),
RachasConNivel AS (
    -- Clasificamos el nivel y normalizamos la fecha en un solo paso
    SELECT 
        identificacion,
        saldo,
        DATE_FORMAT(corte_mes, '%Y-%m-01') as mes_inicio,
        CASE 
            WHEN saldo < 300000 THEN 'N0'
            WHEN saldo < 1000000 THEN 'N1'
            WHEN saldo < 3000000 THEN 'N2'
            WHEN saldo < 5000000 THEN 'N3'
            ELSE 'N4'
        END AS nivel_calculado
    FROM rachas
    WHERE corte_mes <= @fecha_base
),
MallaCompleta AS (
    -- Unimos la malla con los niveles reales y manejamos los meses vacíos como N0
    SELECT 
        c.identificacion,
        cal.mes AS corte_mes,
        COALESCE(rn.nivel_calculado, 'N0') AS nivel
    FROM (
        SELECT identificacion, MIN(DATE_FORMAT(corte_mes, '%Y-%m-01')) as primera_fecha 
        FROM rachas 
        GROUP BY identificacion
    ) c
    CROSS JOIN Calendario cal 
    LEFT JOIN RachasConNivel rn ON c.identificacion = rn.identificacion AND cal.mes = rn.mes_inicio
    WHERE cal.mes >= c.primera_fecha
),
DeteccionRachas AS (
    -- Agrupamos por identificacion y NIVEL para detectar rachas consecutivas del mismo nivel
    SELECT 
        *,
        ROW_NUMBER() OVER(PARTITION BY identificacion ORDER BY corte_mes) - 
        ROW_NUMBER() OVER(PARTITION BY identificacion, nivel ORDER BY corte_mes) as racha_id
    FROM MallaCompleta
),
ConsolidadoRachas AS (
    -- Calculamos la duración y el fin de cada racha detectada
    SELECT 
        identificacion,
        nivel,
        COUNT(*) as racha,
        MAX(corte_mes) as fecha_fin
    FROM DeteccionRachas
    GROUP BY identificacion, nivel, racha_id
    HAVING COUNT(*) >= @n_meses
),
RankingFinal AS (
    -- Aplicamos los criterios de selección: 1. Más larga, 2. Más reciente
    SELECT 
        identificacion,
        racha,
        fecha_fin,
        nivel,
        ROW_NUMBER() OVER(
            PARTITION BY identificacion 
            ORDER BY racha DESC, fecha_fin DESC
        ) as ranking
    FROM ConsolidadoRachas
)
-- 2. Resultado Final con las columnas solicitadas
SELECT 
    identificacion,
    racha,
    DATE_FORMAT(fecha_fin, '%d/%m/%Y') as fecha_fin,
    nivel
FROM RankingFinal
WHERE ranking = 1
ORDER BY racha DESC, fecha_fin DESC;
