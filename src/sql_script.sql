

CREATE DATABASE IF NOT EXISTS cinema_management
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;
USE cinema_management;

INSERT INTO Users (full_name, email, password_hash, role) VALUES ('cinevin_admin', 'cinevin@gmail.com', SHA2('cinevin', 256), 'ADMIN');

UPDATE Users SET role = 'ADMIN' WHERE email = 'abc@gmail.com';
    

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





-- create table ------------------------------------------------------------------------------------------
CREATE TABLE Users (
    user_id INT AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(100) NOT NULL,
    email VARCHAR(150) NOT NULL UNIQUE, 
    password_hash VARCHAR(255) NOT NULL,
    role ENUM('USER', 'ADMIN') NOT NULL DEFAULT 'USER',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT chk_users_full_name CHECK (CHAR_LENGTH(TRIM(full_name)) > 0),
    CONSTRAINT chk_users_email CHECK (email REGEXP '^[^@[:space:]]+@[^@[:space:]]+\\.[^@[:space:]]+$')
) ENGINE=InnoDB;

CREATE TABLE Movies (
    movie_id INT AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(255) NOT NULL,
    description TEXT NULL,
    genre VARCHAR(100) NULL,              
    duration_mins INT NOT NULL,
    poster_url VARCHAR(500) NULL,
    status ENUM('UPCOMING', 'SHOWING', 'STOPPED') NOT NULL DEFAULT 'SHOWING',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT chk_movies_title CHECK (CHAR_LENGTH(TRIM(title)) > 0),
    CONSTRAINT chk_movies_duration CHECK (duration_mins > 0),
    INDEX idx_movies_status (status)
) ENGINE=InnoDB;

CREATE TABLE Rooms (
    room_id INT AUTO_INCREMENT PRIMARY KEY,
    room_name VARCHAR(50) NOT NULL UNIQUE,
    total_seats INT NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    CONSTRAINT chk_rooms_name CHECK (CHAR_LENGTH(TRIM(room_name)) > 0),
    CONSTRAINT chk_rooms_total_seats 
		CHECK (total_seats > 0)
) ENGINE=InnoDB;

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
        
    CONSTRAINT uq_room_seat 
        UNIQUE (room_id, seat_row, seat_number),
    CONSTRAINT chk_seat_row CHECK (CHAR_LENGTH(TRIM(seat_row)) > 0),
    CONSTRAINT chk_seat_number
		CHECK (seat_number > 0)
	
) ENGINE=InnoDB;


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

    INDEX idx_showtimes_lookup (room_id, start_time, end_time),
    INDEX idx_showtimes_movie (movie_id, status)
) ENGINE=InnoDB;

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
        
    -- Ngăn 2 người đặt cùng ghế
    CONSTRAINT uq_showtime_seat 
        UNIQUE (showtime_id, seat_id),
	CONSTRAINT chk_ticket_price
		CHECK (price >= 0),
    INDEX idx_tickets_user (user_id)
) ENGINE=InnoDB;
-- -------------------------------------------------------------------------------------------------






-- DỮ LIỆU MẪU -----------------------------------------------------------------------------


-- Rooms: 4 phòng, mỗi phòng 50 ghế (5 hàng A-E x 10 ghế)------------------------
INSERT INTO Rooms (room_name, total_seats)
VALUES
('Room 01', 50),
('Room 02', 50),
('Room 03', 50),
('Room 04', 50);

-- Seats: tự sinh ghế cho mọi phòng; ghế VIP là hàng B, C, số 3-8---------------------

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

-- Movies: 10 phim (7 đang chiếu, 1 đã dừng, 2 sắp chiếu)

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

-- Showtimes: tự động tạo lịch chiếu cho 3 ngày tới tính từ CURDATE()
--            end_time = start_time + duration_mins của phim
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
SELECT 'Users'     AS bang, COUNT(*) AS so_dong FROM Users
UNION ALL SELECT 'Rooms',     COUNT(*) FROM Rooms
UNION ALL SELECT 'Seats',     COUNT(*) FROM Seats        -- 200
UNION ALL SELECT 'Movies',    COUNT(*) FROM Movies       --  10
UNION ALL SELECT 'Showtimes', COUNT(*) FROM Showtimes;   --  15
