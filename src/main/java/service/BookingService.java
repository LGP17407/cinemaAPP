package service;

import DAO.TicketDAO;
import db.DB_CONNECTION;

import model.ModelTickets;
import util.SqlExceptionUtil;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;

import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;

import java.util.Scanner;
import java.util.Arrays;
import java.util.stream.Collectors;

public class BookingService {

    public static final int MAX_SEATS_PER_BOOKING = 8;

    private final Connection conn;

    public BookingService() {
        conn = DB_CONNECTION.getInstance().createConnection();
    }

    public List<ModelTickets> bookTickets(
        int userId,
        int showtimeId,
        List<String> seatCodes
    ) throws SQLException {

        if (conn == null) {
            throw new SQLException("Không thể kết nối cơ sở dữ liệu.");
        }

        // Chuẩn hóa và loại bỏ mã ghế trùng trên đầu vào
        Set<String> seats = new LinkedHashSet<>();
        if (seatCodes != null) {
            for (String code : seatCodes) {
                if (code != null && !code.isBlank()) {
                    seats.add(code.trim().toUpperCase());
                }
            }
        }

        if (seats.isEmpty()) {
            throw new IllegalArgumentException("Bạn chưa chọn ghế.");
        }

        // Quy đổi mã ghế (vd: A1) sang seat_id theo phòng của suất chiếu; toàn bộ kiểm tra nghiệp vụ do SQL xử lý
        List<Integer> seatIds = new ArrayList<>();
        String findSeatSql =
                "SELECT s.seat_id " +
                "FROM showtimes st " +
                "JOIN seats s ON s.room_id = st.room_id " +
                "WHERE st.showtime_id = ? AND st.is_deleted = 0 " +
                "AND s.seat_row = ? AND s.seat_number = ?";

        try (PreparedStatement ps = conn.prepareStatement(findSeatSql)) {
            for (String code : seats) {
                if (!code.matches("[A-Z]\\d+")) {
                    throw new SQLException("Mã ghế không hợp lệ: " + code, "45000");
                }
                String seatRow = code.substring(0, 1);
                int seatNumber = Integer.parseInt(code.substring(1));

                ps.setInt(1, showtimeId);
                ps.setString(2, seatRow);
                ps.setInt(3, seatNumber);

                try (ResultSet rs = ps.executeQuery()) {
                    if (!rs.next()) {
                        throw new SQLException(
                                "Ghế " + code + " không tồn tại trong phòng của suất chiếu.",
                                "45000"
                        );
                    }
                    seatIds.add(rs.getInt("seat_id"));
                }
            }
        }

        try {
            new TicketDAO().bookTickets(userId, showtimeId, seatIds);
        } catch (SQLException e) {
            if (SqlExceptionUtil.isValidationFailure(e)) {
                throw new SQLException(SqlExceptionUtil.userMessage(e), e.getSQLState(), e.getErrorCode(), e);
            }
            throw e;
        }

        // Đọc lại thông tin vé vừa tạo từ DB
        String placeholders = seatIds.stream().map(id -> "?").collect(Collectors.joining(","));
        String fetchSql =
                "SELECT ticket_id, user_id, showtime_id, seat_id, price, " +
                "DATE_FORMAT(created_at, '%d/%m/%Y %H:%i') AS created_at " +
                "FROM tickets " +
                "WHERE user_id = ? AND showtime_id = ? AND seat_id IN (" + placeholders + ")";

        List<ModelTickets> createdTickets = new ArrayList<>();
        try (PreparedStatement ps = conn.prepareStatement(fetchSql)) {
            ps.setInt(1, userId);
            ps.setInt(2, showtimeId);
            for (int i = 0; i < seatIds.size(); i++) {
                ps.setInt(3 + i, seatIds.get(i));
            }
            try (ResultSet rs = ps.executeQuery()) {
                while (rs.next()) {
                    createdTickets.add(new ModelTickets(
                            rs.getInt("ticket_id"),
                            rs.getInt("user_id"),
                            rs.getInt("showtime_id"),
                            rs.getInt("seat_id"),
                            rs.getDouble("price"),
                            rs.getString("created_at")
                    ));
                }
            }
        }

        return createdTickets;
    }
    

	private static final Scanner scanner = new Scanner(System.in);
	
	public List<ModelTickets> bookTickets() throws SQLException {
	
	    System.out.println("===== BOOK TICKETS =====");
	
	    System.out.print("Nhap User ID: ");
	    int userId = Integer.parseInt(scanner.nextLine());
	
	    System.out.print("Nhap Showtime ID: ");
	    int showtimeId = Integer.parseInt(scanner.nextLine());
	
	    System.out.print("Nhap ma ghe (vd: A1,A2,A3): ");
	    String inputSeats = scanner.nextLine();
	
	    // Chuyển chuỗi ghế thành danh sách
	    List<String> seatCodes =
	            Arrays.asList(inputSeats.split(","));
	
	    // Gọi hàm xử lý đặt vé đã viết trước đó
	    return bookTickets(userId, showtimeId, seatCodes);
	}

	/**
	 * Dữ liệu tóm tắt một vé đã đặt để hiển thị trên giao diện.
	 */
	public record BookedTicketView(
	        int ticketId,
	        String movieTitle,
	        String roomName,
	        String seatCode,
	        String seatType,
	        String showtimeStart,
	        double price,
	        String bookedAt) {
	}

	/**
	 * Lấy danh sách vé đã đặt của người dùng theo email.
	 */
	public static List<BookedTicketView> getBookedTicketsByEmail(String email) throws SQLException {
	    List<BookedTicketView> result = new ArrayList<>();
	    if (email == null || email.isBlank()) {
	        return result;
	    }

	    Connection connection = DB_CONNECTION.getInstance().createConnection();
	    if (connection == null) {
	        throw new SQLException("Không thể kết nối cơ sở dữ liệu.");
	    }

	    String sql = "SELECT t.ticket_id, m.title, r.room_name, "
	               + "CONCAT(s.seat_row, s.seat_number) AS seat_code, s.seat_type, "
	               + "DATE_FORMAT(st.start_time, '%d/%m/%Y %H:%i') AS showtime_start, "
	               + "t.price, "
	               + "DATE_FORMAT(t.created_at, '%d/%m/%Y %H:%i') AS booked_at "
	               + "FROM tickets t "
	               + "JOIN users u ON t.user_id = u.user_id "
	               + "JOIN showtimes st ON t.showtime_id = st.showtime_id "
	               + "JOIN movies m ON st.movie_id = m.movie_id "
	               + "JOIN rooms r ON st.room_id = r.room_id "
	               + "JOIN seats s ON t.seat_id = s.seat_id "
	               + "WHERE u.email = ? "
	               + "ORDER BY t.created_at DESC, t.ticket_id DESC";

	    try (PreparedStatement ps = connection.prepareStatement(sql)) {
	        ps.setString(1, email.trim());
	        try (ResultSet rs = ps.executeQuery()) {
	            while (rs.next()) {
	                result.add(new BookedTicketView(
	                        rs.getInt("ticket_id"),
	                        rs.getString("title"),
	                        rs.getString("room_name"),
	                        rs.getString("seat_code"),
	                        rs.getString("seat_type"),
	                        rs.getString("showtime_start"),
	                        rs.getDouble("price"),
	                        rs.getString("booked_at")
	                ));
	            }
	        }
	    }
	    return result;
	}

}
