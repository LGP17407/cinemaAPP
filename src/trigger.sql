
-- Trigger 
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


