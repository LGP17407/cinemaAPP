
-- STORED PROCEDURES - đăng ký, quản lý suất chiếu & đặt vé

CREATE PROCEDURE sp_register_user(
    IN p_full_name VARCHAR(255),
    IN p_email VARCHAR(255),
    IN p_raw_password VARCHAR(255)
)
BEGIN
    DECLARE v_name VARCHAR(255);
    DECLARE v_email VARCHAR(255);

    SET v_name = TRIM(COALESCE(p_full_name, ''));
    SET v_email = TRIM(COALESCE(p_email, ''));

    IF CHAR_LENGTH(v_name) = 0 OR CHAR_LENGTH(v_email) = 0 OR p_raw_password IS NULL OR p_raw_password = '' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Vui lòng nhập đầy đủ thông tin.';
    END IF;

    IF CHAR_LENGTH(v_name) > 100 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Họ tên tối đa 100 ký tự.';
    END IF;

    IF CHAR_LENGTH(v_email) > 150 OR NOT (v_email REGEXP '^[^@[:space:]]+@[^@[:space:]]+\\.[^@[:space:]]+$') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Email không hợp lệ.';
    END IF;

    IF CHAR_LENGTH(p_raw_password) < 6 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Mật khẩu phải có ít nhất 6 ký tự.';
    END IF;

    INSERT INTO Users (full_name, email, password_hash, role)
    VALUES (v_name, v_email, SHA2(p_raw_password, 256), 'USER');
END //

CREATE PROCEDURE sp_add_showtime(
    IN p_movie_id INT,
    IN p_room_id INT,
    IN p_start_time DATETIME,
    IN p_base_price DECIMAL(10,2)
)
BEGIN
    IF p_movie_id IS NULL OR p_movie_id <= 0 OR p_room_id IS NULL OR p_room_id <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Vui lòng chọn phim và phòng chiếu.';
    END IF;

    IF p_start_time IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Vui lòng nhập giờ bắt đầu hợp lệ.';
    END IF;

    IF p_base_price IS NULL OR p_base_price < 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Giá vé cơ bản không được âm.';
    END IF;

    INSERT INTO Showtimes (movie_id, room_id, start_time, base_price, status)
    VALUES (p_movie_id, p_room_id, p_start_time, p_base_price, 'ACTIVE');
END //

CREATE PROCEDURE sp_update_showtime(
    IN p_showtime_id INT,
    IN p_movie_id INT,
    IN p_room_id INT,
    IN p_start_time DATETIME,
    IN p_base_price DECIMAL(10,2)
)
BEGIN
    IF p_showtime_id IS NULL OR p_showtime_id <= 0 OR p_movie_id IS NULL OR p_movie_id <= 0 OR p_room_id IS NULL OR p_room_id <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Thông tin suất chiếu không hợp lệ.';
    END IF;

    IF p_start_time IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Vui lòng nhập giờ bắt đầu hợp lệ.';
    END IF;

    IF p_base_price IS NULL OR p_base_price < 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Giá vé cơ bản không được âm.';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM Showtimes WHERE showtime_id = p_showtime_id AND is_deleted = FALSE) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Không tìm thấy suất chiếu.';
    END IF;

    UPDATE Showtimes
    SET movie_id = p_movie_id,
        room_id = p_room_id,
        start_time = p_start_time,
        base_price = p_base_price
    WHERE showtime_id = p_showtime_id AND is_deleted = FALSE;
END //

CREATE PROCEDURE sp_book_tickets(
    IN p_user_id INT,
    IN p_showtime_id INT,
    IN p_seat_ids_json JSON
)
BEGIN
    DECLARE v_seat_count INT DEFAULT 0;
    DECLARE v_invalid_count INT DEFAULT 0;
    DECLARE v_room_id INT DEFAULT NULL;
    DECLARE v_base_price DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_lock_count INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_user_id IS NULL OR p_user_id <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bạn chưa đăng nhập hoặc tài khoản không hợp lệ.';
    END IF;

    IF p_showtime_id IS NULL OR p_showtime_id <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Suất chiếu không hợp lệ.';
    END IF;

    IF p_seat_ids_json IS NULL OR JSON_TYPE(p_seat_ids_json) <> 'ARRAY' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Danh sách ghế không hợp lệ.';
    END IF;

    SELECT COUNT(DISTINCT jt.seat_id),
           COALESCE(SUM(CASE WHEN jt.seat_id IS NULL OR jt.seat_id <= 0 THEN 1 ELSE 0 END), 0)
    INTO v_seat_count, v_invalid_count
    FROM JSON_TABLE(
        p_seat_ids_json,
        '$[*]' COLUMNS (seat_id INT PATH '$' NULL ON ERROR)
    ) AS jt;

    IF v_invalid_count > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Mã ghế không hợp lệ.';
    END IF;

    IF v_seat_count = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Vui lòng chọn ít nhất 1 ghế.';
    END IF;

    IF v_seat_count > 8 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Chỉ được đặt tối đa 8 ghế mỗi lần.';
    END IF;

    START TRANSACTION;

    -- Khóa dòng suất chiếu để tránh xung đột đặt vé đồng thời
    BEGIN
        DECLARE CONTINUE HANDLER FOR NOT FOUND BEGIN END;
        SELECT room_id, base_price
        INTO v_room_id, v_base_price
        FROM Showtimes
        WHERE showtime_id = p_showtime_id AND is_deleted = FALSE
        FOR UPDATE;
    END;

    IF v_room_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Không tìm thấy suất chiếu.';
    END IF;

    -- Khóa các ghế được chọn trong DB
    SELECT COUNT(*)
    INTO v_lock_count
    FROM Seats s
    JOIN (
        SELECT DISTINCT jt.seat_id
        FROM JSON_TABLE(
            p_seat_ids_json,
            '$[*]' COLUMNS (seat_id INT PATH '$')
        ) AS jt
    ) AS req ON req.seat_id = s.seat_id
    FOR UPDATE;

    -- Insert toàn bộ vé (Trigger trg_tickets_before_insert và uq_showtime_seat sẽ kiểm tra hợp lệ & chống trùng)
    INSERT INTO Tickets (user_id, showtime_id, seat_id, price)
    SELECT p_user_id, p_showtime_id, req.seat_id, v_base_price
    FROM (
        SELECT DISTINCT jt.seat_id
        FROM JSON_TABLE(
            p_seat_ids_json,
            '$[*]' COLUMNS (seat_id INT PATH '$')
        ) AS jt
    ) AS req;

    COMMIT;
END //

DELIMITER ;
