-- =====================================================================
-- final_cinema_management.sql
-- Yêu cầu: MySQL 8.0.16 trở lên (để các ràng buộc CHECK có hiệu lực)
-- Thứ tự: tạo database -> xóa bảng cũ -> tạo bảng -> thêm dữ liệu mẫu
-- CẢNH BÁO: phần DROP TABLE sẽ XÓA toàn bộ dữ liệu cũ của các bảng này.
-- =====================================================================

CREATE DATABASE IF NOT EXISTS final_cinema_management
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;
USE final_cinema_management;

-- ---------------------------------------------------------------------
-- 0. Xóa bảng cũ (theo thứ tự ngược của khóa ngoại) để chạy lại được nhiều lần
-- ---------------------------------------------------------------------
SET FOREIGN_KEY_CHECKS = 0;
DROP PROCEDURE IF EXISTS sp_register_user;
DROP PROCEDURE IF EXISTS sp_add_showtime;
DROP PROCEDURE IF EXISTS sp_update_showtime;
DROP PROCEDURE IF EXISTS sp_book_tickets;
DROP TABLE IF EXISTS Tickets;
DROP TABLE IF EXISTS Showtimes;
DROP TABLE IF EXISTS Seats;
DROP TABLE IF EXISTS Rooms;
DROP TABLE IF EXISTS Movies;
DROP TABLE IF EXISTS Users;
SET FOREIGN_KEY_CHECKS = 1;

-- 1. Bảng Users (Tài khoản Khách hàng & Admin)
CREATE TABLE Users (
    user_id INT AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(100) NOT NULL,
    email VARCHAR(150) NOT NULL UNIQUE, -- Đã tự động có Index
    password_hash VARCHAR(255) NOT NULL,
    role ENUM('USER', 'ADMIN') NOT NULL DEFAULT 'USER',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT chk_users_full_name CHECK (CHAR_LENGTH(TRIM(full_name)) > 0),
    CONSTRAINT chk_users_email CHECK (email REGEXP '^[^@[:space:]]+@[^@[:space:]]+\\.[^@[:space:]]+$')
) ENGINE=InnoDB;

-- 2. Bảng Movies (Danh sách Phim)
CREATE TABLE Movies (
    movie_id INT AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(255) NOT NULL,
    description TEXT NULL,
    genre VARCHAR(100) NULL,              -- cột thể loại mới
    duration_mins INT NOT NULL,
    poster_url VARCHAR(500) NULL,
    status ENUM('UPCOMING', 'SHOWING', 'STOPPED') NOT NULL DEFAULT 'SHOWING',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT chk_movies_title CHECK (CHAR_LENGTH(TRIM(title)) > 0),
    CONSTRAINT chk_movies_duration CHECK (duration_mins > 0),
    INDEX idx_movies_status (status)
) ENGINE=InnoDB;

-- 3. Bảng Rooms (Phòng chiếu)
CREATE TABLE Rooms (
    room_id INT AUTO_INCREMENT PRIMARY KEY,
    room_name VARCHAR(50) NOT NULL UNIQUE,
    total_seats INT NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    CONSTRAINT chk_rooms_name CHECK (CHAR_LENGTH(TRIM(room_name)) > 0),
    CONSTRAINT chk_rooms_total_seats 
		CHECK (total_seats > 0)
) ENGINE=InnoDB;

-- 4. Bảng Seats (Sơ đồ ghế cố định của từng phòng)
CREATE TABLE Seats (
    seat_id INT AUTO_INCREMENT PRIMARY KEY,
    room_id INT NOT NULL,
    seat_row VARCHAR(5) NOT NULL,	
    seat_number INT NOT NULL,
    
    seat_type ENUM('NORMAL', 'VIP') NOT NULL DEFAULT 'NORMAL',
    status ENUM('AVAILABLE', 'UNAVAILABLE', 'MAINTEINANCE') NOT NULL DEFAULT 'AVAILABLE',
    
    CONSTRAINT fk_seats_room 
        FOREIGN KEY (room_id) REFERENCES Rooms(room_id) 
        ON DELETE RESTRICT ON UPDATE CASCADE,
        
    -- Ràng buộc chống trùng vị trí ghế trong cùng 1 phòng (tự động tạo Index cho room_id)
    CONSTRAINT uq_room_seat 
        UNIQUE (room_id, seat_row, seat_number),
    CONSTRAINT chk_seat_row CHECK (CHAR_LENGTH(TRIM(seat_row)) > 0),
    CONSTRAINT chk_seat_number
		CHECK (seat_number > 0)
	
) ENGINE=InnoDB;

-- 5. Bảng Showtimes (Lịch chiếu phim)

CREATE TABLE Showtimes (
    showtime_id INT AUTO_INCREMENT PRIMARY KEY,
    movie_id INT NOT NULL,
    room_id INT NOT NULL,
    
    start_time DATETIME NOT NULL,
    end_time DATETIME NOT NULL DEFAULT '2000-01-01 00:00:00',
    
    base_price DECIMAL(10,2) NOT NULL,
    
    status ENUM('ACTIVE', 'CANCELLED') NOT NULL DEFAULT 'ACTIVE',
	is_deleted BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    CONSTRAINT fk_showtimes_movie 
        FOREIGN KEY (movie_id) REFERENCES Movies(movie_id) 
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_showtimes_room 
        FOREIGN KEY (room_id) REFERENCES Rooms(room_id) 
        ON DELETE RESTRICT ON UPDATE CASCADE,
        
	CONSTRAINT chk_showtime_price
		CHECK (base_price >= 0),
	CONSTRAINT chk_showtime_time
		CHECK (end_time > start_time),
    -- Tối ưu truy vấn kiểm tra trùng lịch phòng chiếu & lấy lịch theo phim
    INDEX idx_showtimes_lookup (room_id, start_time, end_time),
    INDEX idx_showtimes_movie (movie_id, status)
) ENGINE=InnoDB;

-- 6. Bảng Tickets (Vé đã đặt)
CREATE TABLE Tickets (
    ticket_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    showtime_id INT NOT NULL,
    seat_id INT NOT NULL,
    price DECIMAL(10,2) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    CONSTRAINT fk_tickets_user 
        FOREIGN KEY (user_id) REFERENCES Users(user_id) 
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_tickets_showtime 
        FOREIGN KEY (showtime_id) REFERENCES Showtimes(showtime_id) 
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_tickets_seat 
        FOREIGN KEY (seat_id) REFERENCES Seats(seat_id) 
        ON DELETE RESTRICT ON UPDATE CASCADE,
        
    -- Chốt chặn tuyệt đối: Chống 2 người đặt trùng 1 ghế trong cùng 1 suất chiếu
    CONSTRAINT uq_showtime_seat 
        UNIQUE (showtime_id, seat_id),
	CONSTRAINT chk_ticket_price
		CHECK (price >= 0),
    INDEX idx_tickets_user (user_id)
) ENGINE=InnoDB;

-- =====================================================================
-- TRIGGERS: Ràng buộc liên bảng & tự động tính toán nghiệp vụ trong SQL
-- =====================================================================
DELIMITER //

CREATE TRIGGER trg_showtimes_before_insert
BEFORE INSERT ON Showtimes
FOR EACH ROW
BEGIN
    DECLARE v_duration INT DEFAULT NULL;
    DECLARE v_movie_status VARCHAR(20) DEFAULT NULL;
    DECLARE v_room_exists INT DEFAULT 0;

    IF NEW.start_time IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Vui lòng nhập giờ bắt đầu hợp lệ.';
    END IF;

    IF NEW.base_price < 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Giá vé cơ bản không được âm.';
    END IF;

    SELECT duration_mins, status
    INTO v_duration, v_movie_status
    FROM Movies
    WHERE movie_id = NEW.movie_id;

    IF v_duration IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Không tìm thấy phim đã chọn.';
    END IF;

    IF v_movie_status = 'STOPPED' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Phim đã ngừng chiếu, không thể tạo suất chiếu mới.';
    END IF;

    SELECT COUNT(*) INTO v_room_exists FROM Rooms WHERE room_id = NEW.room_id;
    IF v_room_exists = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Không tìm thấy phòng chiếu đã chọn.';
    END IF;

    -- Tự động tính end_time = start_time + duration_mins
    SET NEW.end_time = DATE_ADD(NEW.start_time, INTERVAL v_duration MINUTE);

    -- Chống trùng khung giờ trong cùng phòng chiếu
    IF NEW.status = 'ACTIVE' AND NEW.is_deleted = FALSE THEN
        IF EXISTS (
            SELECT 1 FROM Showtimes
            WHERE room_id = NEW.room_id
              AND is_deleted = FALSE
              AND status = 'ACTIVE'
              AND start_time < NEW.end_time
              AND end_time > NEW.start_time
        ) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Phòng chiếu đã có suất chiếu khác trùng khung giờ này.';
        END IF;
    END IF;
END //

CREATE TRIGGER trg_showtimes_before_update
BEFORE UPDATE ON Showtimes
FOR EACH ROW
BEGIN
    DECLARE v_duration INT DEFAULT NULL;
    DECLARE v_movie_status VARCHAR(20) DEFAULT NULL;
    DECLARE v_room_exists INT DEFAULT 0;
    DECLARE v_booked INT DEFAULT 0;

    IF OLD.is_deleted = TRUE THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Suất chiếu đã bị xóa, không thể chỉnh sửa.';
    END IF;

    IF OLD.status = 'CANCELLED' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Suất chiếu đã hủy, không thể chỉnh sửa.';
    END IF;

    -- Chặn sửa thông tin lịch/giá nếu suất chiếu đã có khách đặt vé (vẫn cho phép hủy suất)
    IF NEW.movie_id <> OLD.movie_id
       OR NEW.room_id <> OLD.room_id
       OR NEW.start_time <> OLD.start_time
       OR NEW.base_price <> OLD.base_price THEN
        SELECT COUNT(*) INTO v_booked FROM Tickets WHERE showtime_id = OLD.showtime_id;
        IF v_booked > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Suất chiếu đã có vé được đặt, không thể sửa để tránh làm lệch vé của khách.';
        END IF;
    END IF;

    IF NEW.base_price < 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Giá vé cơ bản không được âm.';
    END IF;

    SELECT duration_mins, status
    INTO v_duration, v_movie_status
    FROM Movies
    WHERE movie_id = NEW.movie_id;

    IF v_duration IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Không tìm thấy phim đã chọn.';
    END IF;

    IF NEW.movie_id <> OLD.movie_id AND v_movie_status = 'STOPPED' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Phim đã ngừng chiếu, không thể gán cho suất chiếu.';
    END IF;

    SELECT COUNT(*) INTO v_room_exists FROM Rooms WHERE room_id = NEW.room_id;
    IF v_room_exists = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Không tìm thấy phòng chiếu đã chọn.';
    END IF;

    SET NEW.end_time = DATE_ADD(NEW.start_time, INTERVAL v_duration MINUTE);

    IF NEW.status = 'ACTIVE' AND NEW.is_deleted = FALSE THEN
        IF EXISTS (
            SELECT 1 FROM Showtimes
            WHERE room_id = NEW.room_id
              AND showtime_id <> OLD.showtime_id
              AND is_deleted = FALSE
              AND status = 'ACTIVE'
              AND start_time < NEW.end_time
              AND end_time > NEW.start_time
        ) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Phòng chiếu đã có suất chiếu khác trùng khung giờ này.';
        END IF;
    END IF;
END //

CREATE TRIGGER trg_tickets_before_insert
BEFORE INSERT ON Tickets
FOR EACH ROW
BEGIN
    DECLARE v_user_exists INT DEFAULT 0;
    DECLARE v_st_room_id INT DEFAULT NULL;
    DECLARE v_st_start_time DATETIME DEFAULT NULL;
    DECLARE v_st_base_price DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_st_status VARCHAR(20) DEFAULT NULL;
    DECLARE v_st_deleted BOOLEAN DEFAULT FALSE;
    DECLARE v_movie_status VARCHAR(20) DEFAULT NULL;
    DECLARE v_seat_room_id INT DEFAULT NULL;
    DECLARE v_seat_status VARCHAR(20) DEFAULT NULL;

    SELECT COUNT(*) INTO v_user_exists FROM Users WHERE user_id = NEW.user_id;
    IF v_user_exists = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Tài khoản người dùng không hợp lệ.';
    END IF;

    SELECT st.room_id, st.start_time, st.base_price, st.status, st.is_deleted, m.status
    INTO v_st_room_id, v_st_start_time, v_st_base_price, v_st_status, v_st_deleted, v_movie_status
    FROM Showtimes st
    JOIN Movies m ON m.movie_id = st.movie_id
    WHERE st.showtime_id = NEW.showtime_id;

    IF v_st_room_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Không tìm thấy suất chiếu.';
    END IF;

    IF v_st_deleted = TRUE OR v_st_status <> 'ACTIVE' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Suất chiếu đã bị hủy hoặc không còn hoạt động.';
    END IF;

    IF v_movie_status <> 'SHOWING' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Phim hiện không ở trạng thái đang chiếu.';
    END IF;

    IF v_st_start_time <= NOW() THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Suất chiếu đã bắt đầu, không thể đặt vé.';
    END IF;

    SELECT room_id, status
    INTO v_seat_room_id, v_seat_status
    FROM Seats
    WHERE seat_id = NEW.seat_id;

    IF v_seat_room_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ghế không tồn tại.';
    END IF;

    IF v_seat_room_id <> v_st_room_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ghế không thuộc phòng của suất chiếu này.';
    END IF;

    IF v_seat_status <> 'AVAILABLE' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ghế này hiện không khả dụng để đặt.';
    END IF;

    -- Luôn đồng bộ giá vé từ bảng Showtimes
    SET NEW.price = v_st_base_price;
END //

-- =====================================================================
-- STORED PROCEDURES: Nghiệp vụ đăng ký, quản lý suất chiếu & đặt vé
-- =====================================================================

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

-- =====================================================================
-- DỮ LIỆU MẪU
-- =====================================================================

-- ---------------------------------------------------------------------
-- Users: 1 tài khoản admin để đăng nhập thử
--   email: admin@cinema.com | mật khẩu: 123456 (SHA-256, khớp PasswordUtil)
-- ---------------------------------------------------------------------
INSERT INTO Users (full_name, email, password_hash, role)
VALUES ('Admin', 'admin@cinema.com',
        '8d969eef6ecad3c29a3a629280e686cf0c3f5d5a86aff3ca12020c923adc6c92', 'ADMIN');

-- ---------------------------------------------------------------------
-- Rooms: 4 phòng, mỗi phòng 50 ghế (5 hàng A-E x 10 ghế)
-- ---------------------------------------------------------------------
INSERT INTO Rooms (room_name, total_seats)
VALUES
('Room 01', 50),
('Room 02', 50),
('Room 03', 50),
('Room 04', 50);

-- ---------------------------------------------------------------------
-- Seats: tự sinh ghế cho mọi phòng; ghế VIP là hàng B, C, số 3-8
-- ---------------------------------------------------------------------
INSERT INTO Seats (room_id, seat_row, seat_number, seat_type, status)
SELECT
    r.room_id,
    rows_data.seat_row,
    s.seat_number,
    CASE
        WHEN rows_data.seat_row IN ('B', 'C')
             AND s.seat_number BETWEEN 3 AND 8
        THEN 'VIP'
        ELSE 'NORMAL'
    END AS seat_type,
    'AVAILABLE' AS status
FROM Rooms r
CROSS JOIN (
    SELECT 'A' AS seat_row
    UNION ALL SELECT 'B'
    UNION ALL SELECT 'C'
    UNION ALL SELECT 'D'
    UNION ALL SELECT 'E'
) AS rows_data
CROSS JOIN (
    SELECT 1 AS seat_number
    UNION ALL SELECT 2
    UNION ALL SELECT 3
    UNION ALL SELECT 4
    UNION ALL SELECT 5
    UNION ALL SELECT 6
    UNION ALL SELECT 7
    UNION ALL SELECT 8
    UNION ALL SELECT 9
    UNION ALL SELECT 10
) AS s;

-- ---------------------------------------------------------------------
-- Movies: 10 phim (7 đang chiếu, 1 đã dừng, 2 sắp chiếu)
-- movie_id sinh theo thứ tự 1..10, bảng Showtimes bên dưới dựa vào thứ tự này
-- ---------------------------------------------------------------------
INSERT INTO Movies (title, description, genre, duration_mins, poster_url, status)
VALUES
('Avengers: Endgame',
 'The Avengers assemble for one final battle to restore the universe.',
 'Action / Sci-Fi', 181, 'https://example.com/avengers.jpg', 'SHOWING'),

('Spider-Man: No Way Home',
 'Peter Parker faces the consequences of revealing his identity.',
 'Action / Adventure', 148, 'https://example.com/spiderman.jpg', 'SHOWING'),

('Interstellar',
 'A team of explorers travels beyond this galaxy to discover a future for humanity.',
 'Sci-Fi / Drama', 169, 'https://example.com/interstellar.jpg', 'SHOWING'),

('Inception',
 'A thief who steals corporate secrets through dream-sharing technology.',
 'Sci-Fi / Thriller', 148, 'https://example.com/inception.jpg', 'SHOWING'),

('The Dark Knight',
 'Batman faces the Joker, a criminal mastermind threatening Gotham City.',
 'Action / Crime', 152, 'https://example.com/darkknight.jpg', 'SHOWING'),

('Dune: Part Two',
 'Paul Atreides unites with the Fremen to seek revenge.',
 'Sci-Fi / Adventure', 166, 'https://example.com/dune2.jpg', 'SHOWING'),

('Inside Out 2',
 'Riley enters adolescence and experiences new emotions.',
 'Animation / Family', 96, 'https://example.com/insideout2.jpg', 'SHOWING'),

('The Batman',
 'Batman investigates corruption in Gotham City.',
 'Action / Mystery', 176, 'https://example.com/thebatman.jpg', 'STOPPED'),

('Avatar 3',
 'A new adventure continues the story of Pandora.',
 'Sci-Fi / Adventure', 190, 'https://example.com/avatar3.jpg', 'UPCOMING'),

('Fantastic Four',
 'A new superhero team faces a threat beyond imagination.',
 'Action / Sci-Fi', 115, 'https://example.com/fantasticfour.jpg', 'UPCOMING');

-- ---------------------------------------------------------------------
-- Showtimes: tự động tạo lịch chiếu cho 3 ngày tới tính từ CURDATE()
--            end_time = start_time + duration_mins của phim
-- ---------------------------------------------------------------------
INSERT INTO Showtimes (movie_id, room_id, start_time, end_time, base_price, status)
SELECT
    s.movie_id,
    s.room_id,
    TIMESTAMP(DATE_ADD(CURDATE(), INTERVAL s.day_offset DAY), s.start_clock) AS start_time,
    DATE_ADD(
        TIMESTAMP(DATE_ADD(CURDATE(), INTERVAL s.day_offset DAY), s.start_clock),
        INTERVAL m.duration_mins MINUTE
    ) AS end_time,
    s.base_price,
    'ACTIVE'
FROM (
    -- Ngày +1: Room 01
    SELECT 1 AS movie_id, 1 AS room_id, 1 AS day_offset, '09:00:00' AS start_clock,  90000 AS base_price
    UNION ALL SELECT 2, 1, 1, '13:00:00',  95000
    UNION ALL SELECT 3, 1, 1, '16:30:00', 100000
    -- Ngày +1: Room 02
    UNION ALL SELECT 4, 2, 1, '09:00:00',  85000
    UNION ALL SELECT 5, 2, 1, '13:00:00',  90000
    UNION ALL SELECT 6, 2, 1, '16:30:00', 110000
    -- Ngày +1: Room 03
    UNION ALL SELECT 7, 3, 1, '09:00:00',  80000
    UNION ALL SELECT 1, 3, 1, '13:00:00',  90000
    UNION ALL SELECT 2, 3, 1, '17:00:00',  95000
    -- Ngày +1: Room 04
    UNION ALL SELECT 3, 4, 1, '09:00:00', 100000
    UNION ALL SELECT 4, 4, 1, '13:00:00',  85000
    UNION ALL SELECT 5, 4, 1, '17:00:00',  90000
    -- Ngày +2 và +3
    UNION ALL SELECT 6, 1, 2, '09:00:00', 110000
    UNION ALL SELECT 7, 2, 2, '13:00:00',  80000
    UNION ALL SELECT 1, 3, 3, '18:00:00', 100000
) AS s
JOIN Movies m ON m.movie_id = s.movie_id;

-- ---------------------------------------------------------------------
-- Kiểm tra nhanh sau khi chạy
-- ---------------------------------------------------------------------
SELECT 'Users'     AS bang, COUNT(*) AS so_dong FROM Users
UNION ALL SELECT 'Rooms',     COUNT(*) FROM Rooms
UNION ALL SELECT 'Seats',     COUNT(*) FROM Seats        -- mong đợi: 200
UNION ALL SELECT 'Movies',    COUNT(*) FROM Movies       -- mong đợi: 10
UNION ALL SELECT 'Showtimes', COUNT(*) FROM Showtimes;   -- mong đợi: 15
