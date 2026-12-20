/* =====================================================================
   PRY2205 - Consulta de Bases de Datos
   Evaluacion Final Transversal
   Caso: PANGOPLIN
   Alumno: Pablo Ibacache
   Usuarios: ADMIN (o SYSTEM) / PRY2205_EFT / PRY2205_EFT_DES /
             PRY2205_EFT_CON

   ORDEN DE EJECUCION
     1. ADMIN o SYSTEM   : Caso 1 (usuarios, roles, privilegios)
     2. PRY2205_EFT      : script del curso que crea y pobla las tablas,
                           luego Caso 1 (sinonimos y privilegios)
     3. PRY2205_EFT_DES  : Caso 2 (informe de cobro mensual)
     4. PRY2205_EFT      : Caso 3 (vista e indices)
     5. PRY2205_EFT_CON  : ejecucion de los informes del Caso 2 y 3
   ===================================================================== */


/* #####################################################################
   USUARIO ADMIN (Oracle Cloud) o SYSTEM (Oracle XE local)
   ##################################################################### */
SHOW USER;

-- ---------------------------------------------------------------------
-- CASO 1: ESTRATEGIA DE SEGURIDAD
-- ---------------------------------------------------------------------

-- Limpieza: permite re-ejecutar el script sin errores
BEGIN
    FOR u IN (SELECT username FROM dba_users
              WHERE username IN ('PRY2205_EFT', 'PRY2205_EFT_DES', 'PRY2205_EFT_CON')) LOOP
        EXECUTE IMMEDIATE 'DROP USER ' || u.username || ' CASCADE';
    END LOOP;
    FOR r IN (SELECT role FROM dba_roles
              WHERE role IN ('PRY2205_ROL_D', 'PRY2205_ROL_C')) LOOP
        EXECUTE IMMEDIATE 'DROP ROLE ' || r.role;
    END LOOP;
    FOR s IN (SELECT synonym_name FROM dba_synonyms
              WHERE owner = 'PUBLIC' AND table_owner = 'PRY2205_EFT') LOOP
        EXECUTE IMMEDIATE 'DROP PUBLIC SYNONYM ' || s.synonym_name;
    END LOOP;
END;
/

-- Creacion de usuarios
-- Contrasenas: minimo 12 caracteres, 1 minuscula, 2 mayusculas,
-- 2 numeros y sin el nombre de la cuenta
-- En Oracle Cloud reemplazar el tablespace USERS por DATA
CREATE USER pry2205_eft
IDENTIFIED BY "Owner.Pango2024"
DEFAULT TABLESPACE users
TEMPORARY TABLESPACE temp
QUOTA 10M ON users;

CREATE USER pry2205_eft_des
IDENTIFIED BY "Develop.Pango2024"
DEFAULT TABLESPACE users
TEMPORARY TABLESPACE temp
QUOTA 10M ON users;

CREATE USER pry2205_eft_con
IDENTIFIED BY "Consult.Pango2024"
DEFAULT TABLESPACE users
TEMPORARY TABLESPACE temp
QUOTA 10M ON users;

-- Creacion de roles
-- Agrupan los privilegios de consulta sobre las tablas de PRY2205_EFT;
-- esos privilegios los otorga el dueno de las tablas (seccion EFT)
CREATE ROLE pry2205_rol_d;
CREATE ROLE pry2205_rol_c;

-- Privilegios de sistema INDIVIDUALES: cada conjunto lo necesita un
-- solo usuario, por lo que un rol no aporta (principio de menor
-- privilegio). Crear indices sobre tablas propias no requiere privilegio
GRANT CREATE SESSION TO pry2205_eft, pry2205_eft_des, pry2205_eft_con;

GRANT CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
      CREATE SYNONYM, CREATE PUBLIC SYNONYM
   TO pry2205_eft;

GRANT CREATE SEQUENCE, CREATE TRIGGER, CREATE TABLE
   TO pry2205_eft_des;

-- Asignacion de roles
GRANT pry2205_rol_d TO pry2205_eft_des;
GRANT pry2205_rol_c TO pry2205_eft_con;


/* #####################################################################
   USUARIO PRY2205_EFT
   ##################################################################### */
SHOW USER;

-- ---------------------------------------------------------------------
-- CASO 1: ESTRATEGIA DE SEGURIDAD
-- Antes de esta seccion, ejecutar conectado como PRY2205_EFT el script
-- del curso que crea y pobla las tablas del modelo
-- ---------------------------------------------------------------------

-- Sinonimos PUBLICOS: objetos que usan otros usuarios (DES y CON), asi
-- no necesitan conocer el nombre real ni el esquema de las tablas
CREATE OR REPLACE PUBLIC SYNONYM syn_cliente      FOR pry2205_eft.cliente;
CREATE OR REPLACE PUBLIC SYNONYM syn_tarjeta      FOR pry2205_eft.tarjeta_cliente;
CREATE OR REPLACE PUBLIC SYNONYM syn_cuota        FOR pry2205_eft.cuota_transac_tarjeta_cliente;
CREATE OR REPLACE PUBLIC SYNONYM syn_pago_mensual FOR pry2205_eft.pago_mensual_tarjeta_cliente;
CREATE OR REPLACE PUBLIC SYNONYM syn_cobro_mensual FOR pry2205_eft.cobro_mensual_tarjeta;

-- Sinonimos PRIVADOS: tablas que solo usa PRY2205_EFT para la vista
-- del Caso 3, no hace falta exponerlas al resto de los usuarios
CREATE OR REPLACE SYNONYM syn_tipo_cliente FOR tipo_cliente;
CREATE OR REPLACE SYNONYM syn_profesion    FOR profesion_oficio;
CREATE OR REPLACE SYNONYM syn_comuna       FOR comuna;
CREATE OR REPLACE SYNONYM syn_region       FOR region;

-- Privilegios del rol PRY2205_ROL_D: solo las tablas estrictamente
-- necesarias para construir el informe del Caso 2
GRANT SELECT ON syn_cliente      TO pry2205_rol_d;
GRANT SELECT ON syn_tarjeta      TO pry2205_rol_d;
GRANT SELECT ON syn_cuota        TO pry2205_rol_d;
GRANT SELECT ON syn_pago_mensual TO pry2205_rol_d;

-- Privilegio INDIVIDUAL sobre la tabla del informe: PRY2205_EFT_DES
-- debe poder darle permiso de lectura a PRY2205_EFT_CON, y WITH GRANT
-- OPTION no se puede otorgar a traves de un rol
GRANT SELECT, INSERT, DELETE ON syn_cobro_mensual
   TO pry2205_eft_des WITH GRANT OPTION;


/* #####################################################################
   USUARIO PRY2205_EFT_DES
   ##################################################################### */
SHOW USER;

-- ---------------------------------------------------------------------
-- CASO 2: CREACION DE INFORME
-- Cobro mensual por tarjeta. El periodo se ingresa como AAAAMM
-- (para simular marzo de 2024 ingresar 202403)
-- ---------------------------------------------------------------------

-- Elimina el proceso del periodo si ya se habia ejecutado
DELETE FROM syn_cobro_mensual
WHERE fecha_proceso = TO_NUMBER('&&ANNO_MES_PROCESO');

INSERT INTO syn_cobro_mensual
    (fecha_proceso, nro_tarjeta, run_cliente, nombre_cliente,
     cupo_total_asignado, cupo_disponible_antes_pago, valor_pago_mes,
     saldo_pago_mes_ant, valor_total_pagar_mes, cupo_disponible_dp_pago,
     fecha_ultimo_pago)
SELECT
    TO_NUMBER(TO_CHAR(TO_DATE('&&ANNO_MES_PROCESO', 'YYYYMM'), 'YYYYMM'))
                                                                AS fecha_proceso,
    t.nro_tarjeta                                               AS nro_tarjeta,
    c.numrun || '-' || c.dvrun                                  AS run_cliente,
    UPPER(c.pnombre || ' ' || c.appaterno)                      AS nombre_cliente,
    t.cupo_compra + t.cupo_super_avance                         AS cupo_total_asignado,
    t.cupo_disp_compra + t.cupo_disp_sp_avance                  AS cupo_disponible_antes_pago,
    -- Cuotas que vencen en el mes de proceso
    SUM(cu.valor_cuota)                                         AS valor_pago_mes,
    -- Saldo que quedo pendiente en el pago que vencia en el mes de proceso
    NVL((SELECT SUM(p.saldo_por_pagar)
           FROM syn_pago_mensual p
          WHERE p.nro_tarjeta = t.nro_tarjeta
            AND TO_CHAR(p.fecha_vencimiento, 'YYYYMM') = '&&ANNO_MES_PROCESO'), 0)
                                                                AS saldo_pago_mes_ant,
    SUM(cu.valor_cuota)
    + NVL((SELECT SUM(p.saldo_por_pagar)
             FROM syn_pago_mensual p
            WHERE p.nro_tarjeta = t.nro_tarjeta
              AND TO_CHAR(p.fecha_vencimiento, 'YYYYMM') = '&&ANNO_MES_PROCESO'), 0)
                                                                AS valor_total_pagar_mes,
    t.cupo_disp_compra + t.cupo_disp_sp_avance + SUM(cu.valor_cuota)
                                                                AS cupo_disponible_dp_pago,
    -- Fecha de la ultima cuota que debe pagar la tarjeta
    (SELECT MAX(cu2.fecha_venc_cuota)
       FROM syn_cuota cu2
      WHERE cu2.nro_tarjeta = t.nro_tarjeta)                    AS fecha_ultimo_pago
FROM syn_tarjeta t
JOIN syn_cliente c
  ON c.numrun = t.numrun
JOIN syn_cuota cu
  ON cu.nro_tarjeta = t.nro_tarjeta
WHERE TO_CHAR(cu.fecha_venc_cuota, 'YYYYMM') = '&&ANNO_MES_PROCESO'
GROUP BY t.nro_tarjeta, c.numrun, c.dvrun, c.pnombre, c.appaterno,
         t.cupo_compra, t.cupo_super_avance,
         t.cupo_disp_compra, t.cupo_disp_sp_avance;

COMMIT;

UNDEFINE ANNO_MES_PROCESO

-- Permiso de lectura para el usuario que ejecutara los informes
GRANT SELECT ON syn_cobro_mensual TO pry2205_eft_con;

SELECT fecha_proceso, nro_tarjeta, run_cliente, nombre_cliente,
       cupo_total_asignado, cupo_disponible_antes_pago, valor_pago_mes,
       saldo_pago_mes_ant, valor_total_pagar_mes, cupo_disponible_dp_pago,
       fecha_ultimo_pago
  FROM syn_cobro_mensual
 ORDER BY fecha_proceso, valor_total_pagar_mes;


/* #####################################################################
   USUARIO PRY2205_EFT
   ##################################################################### */
SHOW USER;

-- ---------------------------------------------------------------------
-- CASO 3.1: CREACION DE VISTA
-- Informacion completa de cada cliente con una de sus tarjetas
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_info_cliente_completa AS
SELECT
    ROW_NUMBER() OVER (ORDER BY x.numrun)                       AS nro,
    TO_CHAR(x.numrun, '99G999G999', 'NLS_NUMERIC_CHARACTERS = '',.''')
        || '-' || UPPER(x.dvrun)                                AS run_cliente,
    x.nombre_cliente,
    x.nombre_tipo_cliente,
    x.profesion,
    x.nombre_comuna,
    x.nombre_region,
    CASE
        WHEN x.cod_tipo_cliente BETWEEN 10 AND 20 THEN 'ALTO INGRESO'
        WHEN x.cod_tipo_cliente = 30              THEN 'MEDIO INGRESO'
        ELSE 'BAJO INGRESO'
    END                                                         AS segmento_ingreso,
    x.numero_tarjeta
FROM (
      SELECT
          c.numrun                                              AS numrun,
          c.dvrun                                               AS dvrun,
          INITCAP(c.pnombre || ' ' || c.appaterno)              AS nombre_cliente,
          tc.nombre_tipo_cliente                                AS nombre_tipo_cliente,
          po.nombre_prof_ofic                                   AS profesion,
          co.nombre_comuna                                      AS nombre_comuna,
          r.nombre_region                                       AS nombre_region,
          c.cod_tipo_cliente                                    AS cod_tipo_cliente,
          -- Si tiene mas de una tarjeta se muestra solo una
          NVL(MIN(t.nro_tarjeta), 0)                            AS numero_tarjeta
      FROM syn_cliente c
      JOIN syn_tipo_cliente tc
        ON tc.cod_tipo_cliente = c.cod_tipo_cliente
      JOIN syn_profesion po
        ON po.cod_prof_ofic = c.cod_prof_ofic
      JOIN syn_comuna co
        ON co.cod_region    = c.cod_region
       AND co.cod_provincia = c.cod_provincia
       AND co.cod_comuna    = c.cod_comuna
      JOIN syn_region r
        ON r.cod_region = c.cod_region
      LEFT JOIN syn_tarjeta t
             ON t.numrun = c.numrun
      GROUP BY c.numrun, c.dvrun, c.pnombre, c.appaterno,
               tc.nombre_tipo_cliente, po.nombre_prof_ofic,
               co.nombre_comuna, r.nombre_region, c.cod_tipo_cliente
     ) x
ORDER BY nro ASC
WITH READ ONLY;

-- Sinonimo PUBLICO de la vista: la consulta PRY2205_EFT_CON
CREATE OR REPLACE PUBLIC SYNONYM syn_info_cliente FOR pry2205_eft.vw_info_cliente_completa;

-- Permiso de lectura de la vista para PRY2205_EFT_CON (a traves de su rol)
GRANT SELECT ON syn_info_cliente TO pry2205_rol_c;

SELECT * FROM syn_info_cliente;

-- ---------------------------------------------------------------------
-- CASO 3.2: CREACION DE INDICES
-- ---------------------------------------------------------------------

-- Plan de ejecucion ANTES de crear los indices (accesos FULL)
EXPLAIN PLAN FOR
SELECT * FROM syn_info_cliente;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

-- Indices sobre las claves foraneas que usa la vista para unir tablas
-- (Oracle no crea indices automaticos para las FK)
CREATE INDEX idx_tarjeta_numrun
    ON tarjeta_cliente (numrun, nro_tarjeta);

CREATE INDEX idx_cliente_comuna
    ON cliente (cod_region, cod_provincia, cod_comuna);

CREATE INDEX idx_cliente_tipo_prof
    ON cliente (cod_tipo_cliente, cod_prof_ofic);

-- Plan de ejecucion DESPUES de crear los indices (accesos por INDEX)
EXPLAIN PLAN FOR
SELECT * FROM syn_info_cliente;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);


/* #####################################################################
   USUARIO PRY2205_EFT_CON
   ##################################################################### */
SHOW USER;

-- Ejecucion del informe del Caso 2 (permiso otorgado por PRY2205_EFT_DES)
SELECT fecha_proceso, nro_tarjeta, run_cliente, nombre_cliente,
       cupo_total_asignado, cupo_disponible_antes_pago, valor_pago_mes,
       saldo_pago_mes_ant, valor_total_pagar_mes, cupo_disponible_dp_pago,
       fecha_ultimo_pago
  FROM syn_cobro_mensual
 ORDER BY fecha_proceso, valor_total_pagar_mes;

-- Ejecucion del informe del Caso 3 (permiso otorgado por PRY2205_EFT)
SELECT * FROM syn_info_cliente;
