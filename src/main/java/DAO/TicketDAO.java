
package DAO;

import db.DB_CONNECTION;

import java.sql.*;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.stream.Collectors;

public class TicketDAO {

    /**
     * ID các ghế đã đặt của một suất chiếu
     * (để tô xám trên sơ đồ ghế).
     */
    public Set<Integer> getBookedSeatIds(int showtimeId) throws SQLException {

        Set<Integer> ids = new HashSet<>();

        String sql = "SELECT seat_id FROM tickets WHERE showtime_id=?";

        Connection c = DB_CONNECTION.getInstance().createConnection();
        if (c == null) {
            throw new SQLException("Không thể kết nối cơ sở dữ liệu.");
        }

        try (PreparedStatement ps = c.prepareStatement(sql)) {

            ps.setInt(1, showtimeId);

            try (ResultSet rs = ps.executeQuery()) {
                while (rs.next()) {
                    ids.add(rs.getInt(1));
                }
            }
        }

        return ids;
    }

    /**
     * Đặt vé qua Stored Procedure sp_book_tickets (transaction + lock + validate + trigger trong SQL).
     */
    public void bookTickets(int userId, int showtimeId,
                            List<Integer> seatIds) throws SQLException {

        Connection c = DB_CONNECTION.getInstance().createConnection();
        if (c == null) {
            throw new SQLException("Không thể kết nối cơ sở dữ liệu.");
        }

        String seatIdsJson = (seatIds == null || seatIds.isEmpty())
                ? "[]"
                : "[" + seatIds.stream()
                        .map(String::valueOf)
                        .collect(Collectors.joining(",")) + "]";

        String sql = "{CALL sp_book_tickets(?, ?, ?)}";

        try (CallableStatement cs = c.prepareCall(sql)) {
            cs.setInt(1, userId);
            cs.setInt(2, showtimeId);
            cs.setString(3, seatIdsJson);
            cs.execute();
        }
    }
}
