\set ON_ERROR_STOP on
BEGIN;

-- Корректные данные. Фиксированные отрицательные ID отделяют тестовые строки.
INSERT INTO coworking_location (location_id, code, name, address) VALUES
    (-1, 'TEST-NORTH', 'Север', 'ул. Мира, 10'),
    (-2, 'TEST-SOUTH', 'Юг', 'ул. Мира, 20');
INSERT INTO app_user (user_id, email, full_name) VALUES (-1, 'guest@example.com', 'Алиса');
INSERT INTO app_user (user_id, email, full_name, role, staff_location_id)
VALUES (-2, 'staff@example.com', 'Борис', 'staff', -1);
INSERT INTO room (room_id, location_id, code, capacity) VALUES
    (-1, -1, 'A101', 6), (-2, -1, 'A102', 4), (-3, -2, 'A101', 8);
INSERT INTO equipment (equipment_id, name) VALUES (-1, 'Проектор'), (-2, 'Доска');
INSERT INTO room_equipment (room_id, equipment_id) VALUES (-1, -1), (-2, -1), (-1, -2);

-- Соседние слоты и одинаковое время в разных помещениях разрешены.
INSERT INTO booking (booking_id, room_id, user_id, starts_at, ends_at) VALUES
    (-1, -1, -1, now() + interval '24 hours', now() + interval '25 hours'),
    (-2, -1, -1, now() + interval '25 hours', now() + interval '26 hours'),
    (-3, -2, -1, now() + interval '24 hours', now() + interval '25 hours');
INSERT INTO booking (booking_id, room_id, user_id, starts_at, ends_at, status, cancellation_reason)
VALUES (-4, -1, -1, now() + interval '24 hours', now() + interval '25 hours', 'cancelled', 'Смена планов');

INSERT INTO room_closure (closure_id, room_id, closed_by, reason)
VALUES (-1, -3, -2, 'Ремонт');
INSERT INTO balance_topup (topup_id, user_id, provider_ref, amount)
VALUES (-1, -1, 'test-payment-1', 500.00);

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM app_user WHERE user_id = -1 AND role = 'guest' AND created_at = now())
        OR NOT EXISTS (SELECT 1 FROM room_equipment WHERE room_id = -1 AND equipment_id = -1 AND quantity = 1)
        OR NOT EXISTS (SELECT 1 FROM booking WHERE booking_id = -1 AND status = 'confirmed' AND created_at = now())
        OR NOT EXISTS (SELECT 1 FROM room_closure WHERE closure_id = -1 AND starts_at = now() AND ends_at IS NULL)
        OR NOT EXISTS (SELECT 1 FROM balance_topup WHERE topup_id = -1 AND status = 'pending' AND created_at = now()) THEN
        RAISE EXCEPTION 'Не сработали значения DEFAULT';
    END IF;
END;
$$;
\echo Позитивные вставки и значения DEFAULT проверены

-- Проверяем код ошибки и имя ограничения либо столбца для NOT NULL.
CREATE FUNCTION pg_temp.expect_error(test_sql text, expected_state text, expected_name text)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE
    actual_state text;
    actual_constraint text;
    actual_column text;
BEGIN
    EXECUTE test_sql;
    RAISE EXCEPTION 'Ожидалась ошибка % (%), запрос выполнился: %', expected_state, expected_name, test_sql;
EXCEPTION WHEN integrity_constraint_violation THEN
    GET STACKED DIAGNOSTICS actual_state = RETURNED_SQLSTATE,
        actual_constraint = CONSTRAINT_NAME, actual_column = COLUMN_NAME;
    IF actual_state <> expected_state OR expected_name NOT IN (actual_constraint, actual_column) THEN
        RAISE EXCEPTION 'Ожидалась ошибка % (%), получена % (% %): %',
            expected_state, expected_name, actual_state, actual_constraint, actual_column, test_sql;
    END IF;
    RETURN 1;
END;
$$;

-- 23505: дубликат первичного или альтернативного ключа.
SELECT sum(pg_temp.expect_error(test_sql, '23505', expected_name)) AS key_checks
FROM (VALUES
    ($q$UPDATE coworking_location SET location_id = -1 WHERE location_id = -2$q$, 'coworking_location_pkey'),
    ($q$UPDATE app_user SET user_id = -1 WHERE user_id = -2$q$, 'app_user_pkey'),
    ($q$UPDATE room SET room_id = -1 WHERE room_id = -2$q$, 'room_pkey'),
    ($q$UPDATE equipment SET equipment_id = -1 WHERE equipment_id = -2$q$, 'equipment_pkey'),
    ($q$INSERT INTO room_equipment (room_id, equipment_id) VALUES (-1, -1)$q$, 'room_equipment_pkey'),
    ($q$UPDATE booking SET booking_id = -1 WHERE booking_id = -2$q$, 'booking_pkey'),
    ($q$INSERT INTO room_closure (closure_id, room_id, closed_by, reason) VALUES (-1, -3, -2, 'Ремонт')$q$, 'room_closure_pkey'),
    ($q$INSERT INTO balance_topup (topup_id, user_id, provider_ref, amount) VALUES (-1, -1, 'test-payment-2', 100)$q$, 'balance_topup_pkey'),
    ($q$UPDATE coworking_location SET code = 'TEST-NORTH' WHERE location_id = -2$q$, 'coworking_location_code_key'),
    ($q$UPDATE app_user SET email = 'guest@example.com' WHERE user_id = -2$q$, 'app_user_email_key'),
    ($q$UPDATE room SET code = 'A101' WHERE room_id = -2$q$, 'room_location_code_key'),
    ($q$UPDATE equipment SET name = 'Проектор' WHERE equipment_id = -2$q$, 'equipment_name_key'),
    ($q$INSERT INTO balance_topup (user_id, provider_ref, amount) VALUES (-1, 'test-payment-1', 100)$q$, 'balance_topup_provider_ref_key')
) AS tests(test_sql, expected_name);

-- 23502: NULL в каждом обязательном столбце, включая поля первичных ключей.
SELECT sum(pg_temp.expect_error(
    format('UPDATE %I SET %I = NULL WHERE %s', table_name, column_name, fixture), '23502', column_name
)) AS not_null_checks
FROM (VALUES
    ('coworking_location', 'location_id = -1', ARRAY['location_id', 'code', 'name', 'address']),
    ('app_user', 'user_id = -1', ARRAY['user_id', 'email', 'full_name', 'role', 'created_at']),
    ('room', 'room_id = -1', ARRAY['room_id', 'location_id', 'code', 'capacity']),
    ('equipment', 'equipment_id = -1', ARRAY['equipment_id', 'name']),
    ('room_equipment', 'room_id = -1 AND equipment_id = -1', ARRAY['room_id', 'equipment_id', 'quantity']),
    ('booking', 'booking_id = -1', ARRAY['booking_id', 'room_id', 'user_id', 'starts_at', 'ends_at', 'status', 'created_at']),
    ('room_closure', 'closure_id = -1', ARRAY['closure_id', 'room_id', 'closed_by', 'starts_at', 'reason']),
    ('balance_topup', 'topup_id = -1', ARRAY['topup_id', 'user_id', 'provider_ref', 'amount', 'status', 'created_at'])
) AS tables(table_name, fixture, columns)
CROSS JOIN LATERAL unnest(columns) AS column_name;

-- 23503: отсутствующая родительская строка или удаление строки с ON DELETE RESTRICT.
SELECT sum(pg_temp.expect_error(test_sql, '23503', expected_name)) AS fk_checks
FROM (VALUES
    ($q$UPDATE app_user SET staff_location_id = -999 WHERE user_id = -2$q$, 'app_user_staff_location_id_fkey'),
    ($q$UPDATE room SET location_id = -999 WHERE room_id = -1$q$, 'room_location_id_fkey'),
    ($q$UPDATE room_equipment SET room_id = -999 WHERE room_id = -1 AND equipment_id = -1$q$, 'room_equipment_room_id_fkey'),
    ($q$UPDATE room_equipment SET equipment_id = -999 WHERE room_id = -1 AND equipment_id = -1$q$, 'room_equipment_equipment_id_fkey'),
    ($q$UPDATE booking SET room_id = -999 WHERE booking_id = -1$q$, 'booking_room_id_fkey'),
    ($q$UPDATE booking SET user_id = -999 WHERE booking_id = -1$q$, 'booking_user_id_fkey'),
    ($q$UPDATE room_closure SET room_id = -999 WHERE closure_id = -1$q$, 'room_closure_room_id_fkey'),
    ($q$UPDATE room_closure SET closed_by = -999 WHERE closure_id = -1$q$, 'room_closure_closed_by_fkey'),
    ($q$UPDATE balance_topup SET user_id = -999 WHERE topup_id = -1$q$, 'balance_topup_user_id_fkey'),
    ($q$DELETE FROM room WHERE room_id = -1$q$, 'booking_room_id_fkey')
) AS tests(test_sql, expected_name);

-- 23514: нарушение CHECK.
SELECT sum(pg_temp.expect_error(test_sql, '23514', expected_name)) AS check_checks
FROM (VALUES
    ($q$UPDATE app_user SET email = 'no-at-sign' WHERE user_id = -1$q$, 'app_user_email_valid'),
    ($q$UPDATE app_user SET role = 'unknown' WHERE user_id = -1$q$, 'app_user_role_valid'),
    ($q$UPDATE app_user SET staff_location_id = NULL WHERE user_id = -2$q$, 'app_user_staff_location'),
    ($q$UPDATE app_user SET staff_location_id = -1 WHERE user_id = -1$q$, 'app_user_staff_location'),
    ($q$UPDATE room SET capacity = 0 WHERE room_id = -1$q$, 'room_capacity_positive'),
    ($q$UPDATE room_equipment SET quantity = 0 WHERE room_id = -1 AND equipment_id = -1$q$, 'room_equipment_quantity_positive'),
    ($q$UPDATE booking SET ends_at = starts_at - interval '1 minute' WHERE booking_id = -1$q$, 'booking_period_valid'),
    ($q$UPDATE booking SET status = 'unknown' WHERE booking_id = -1$q$, 'booking_status_valid'),
    ($q$UPDATE booking SET status = 'cancelled' WHERE booking_id = -1$q$, 'booking_cancellation_reason_valid'),
    ($q$UPDATE booking SET cancellation_reason = '   ' WHERE booking_id = -4$q$, 'booking_cancellation_reason_valid'),
    ($q$UPDATE room_closure SET ends_at = starts_at WHERE closure_id = -1$q$, 'room_closure_period_valid'),
    ($q$UPDATE room_closure SET reason = '   ' WHERE closure_id = -1$q$, 'room_closure_reason_required'),
    ($q$UPDATE balance_topup SET amount = 0 WHERE topup_id = -1$q$, 'balance_topup_amount_positive'),
    ($q$UPDATE balance_topup SET amount = 'NaN' WHERE topup_id = -1$q$, 'balance_topup_amount_positive'),
    ($q$UPDATE balance_topup SET status = 'unknown' WHERE topup_id = -1$q$, 'balance_topup_status_valid')
) AS tests(test_sql, expected_name);

-- 23P01: две подтверждённые брони одного помещения пересекаются.
SELECT pg_temp.expect_error(
    $q$INSERT INTO booking (room_id, user_id, starts_at, ends_at)
       VALUES (-1, -1, now() + interval '24 hours 30 minutes', now() + interval '25 hours')$q$,
    '23P01', 'booking_no_overlap'
) AS overlap_check;

-- После отмены тот же слот можно занять снова.
UPDATE booking SET status = 'cancelled', cancellation_reason = 'Смена планов' WHERE booking_id = -1;
UPDATE booking SET status = 'confirmed', cancellation_reason = NULL WHERE booking_id = -4;

-- ON DELETE CASCADE с обеих сторон связи оборудования с помещением.
INSERT INTO room (room_id, location_id, code, capacity) VALUES (-4, -2, 'A103', 4);
INSERT INTO room_equipment (room_id, equipment_id) VALUES (-4, -1);
DELETE FROM room WHERE room_id = -4;
DELETE FROM equipment WHERE equipment_id = -2;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM room_equipment WHERE room_id = -4 OR equipment_id = -2)
        OR NOT EXISTS (SELECT 1 FROM room_equipment WHERE room_id = -1 AND equipment_id = -1) THEN
        RAISE EXCEPTION 'Не сработал ON DELETE CASCADE';
    END IF;
END;
$$;
\echo Слот после отмены и ON DELETE CASCADE проверены

ROLLBACK;
