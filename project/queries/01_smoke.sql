SELECT version();

BEGIN;

INSERT INTO room (code, capacity) VALUES ('A101', 4), ('A102', 6);
INSERT INTO app_user (email, full_name) VALUES ('a@example.com', 'Алиса');

INSERT INTO booking (room_id, user_id)
SELECT room.room_id, app_user.user_id
FROM room CROSS JOIN app_user
WHERE room.code = 'A101' AND app_user.email = 'a@example.com';

SELECT code, capacity FROM room ORDER BY code;
SELECT email, full_name FROM app_user ORDER BY email;
SELECT room.code, app_user.email
FROM booking
JOIN room USING (room_id)
JOIN app_user USING (user_id)
ORDER BY room.code, app_user.email;

ROLLBACK;

-- Выполнить отдельно. Ожидается нарушение booking_room_id_fkey (SQLSTATE 23503).
-- INSERT INTO booking (room_id, user_id) VALUES (999999, 999999);
