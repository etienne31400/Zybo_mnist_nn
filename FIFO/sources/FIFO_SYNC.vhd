library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.pkg_math_utils.all;

entity FIFO_SYNC is
  generic(
    g_DATA_WIDTH : integer := 16;
    g_FIFO_SIZE  : integer := 16
  );
  port (
    CLK_i         : in  std_logic;
    RST_i         : in  std_logic;
    RD_EN_i       : in  std_logic;
    DATA_OUT_o    : out std_logic_vector(g_DATA_WIDTH-1 downto 0);
    DATA_IN_i     : in  std_logic_vector(g_DATA_WIDTH-1 downto 0);
    WR_EN_i       : in  std_logic;
    FIFO_FULL_o   : out std_logic;
    FIFO_EMPTY_o  : out std_logic
  );
end entity;

architecture rtl of FIFO_SYNC is
  type t_fifo_mem is array (0 to g_FIFO_SIZE-1) of std_logic_vector(g_DATA_WIDTH-1 downto 0);
  signal i_fifo_mem           : t_fifo_mem := (others => (others => '0'));
  signal i_fifo_count         : std_logic_vector(log2(g_FIFO_SIZE) downto 0);
  signal i_data_out           : std_logic_vector(g_DATA_WIDTH-1 downto 0);
  signal i_fifo_full          : std_logic;
  signal i_fifo_empty         : std_logic;
  signal i_data_in            : std_logic_vector(g_DATA_WIDTH-1 downto 0);
  signal i_wr_en              : std_logic;
  signal i_rd_en              : std_logic;
  signal i_rd_ok              : std_logic;
  signal i_wr_ok              : std_logic;
begin

  DATA_OUT_o      <= i_data_out;
  FIFO_FULL_o     <= i_fifo_full;
  FIFO_EMPTY_o    <= i_fifo_empty;

  i_data_in       <= DATA_IN_i;
  i_wr_en         <= WR_EN_i;
  i_rd_en         <= RD_EN_i;

  process(CLK_i, RST_i)
  begin
    if RST_i = '1' then
      i_fifo_count <= (others => '0');
      i_data_out <= (others => '0');
      i_fifo_mem <= (others => (others => '0'));
    
    elsif rising_edge(CLK_i) then
      if (i_rd_ok and i_wr_ok) = '1' then
        i_data_out <= i_fifo_mem(to_integer(unsigned(i_fifo_count)) - 1);
        i_fifo_mem <= i_data_in & i_fifo_mem(0 to g_FIFO_SIZE-2);
      elsif i_rd_ok ='1' then
        i_fifo_count <= std_logic_vector(unsigned(i_fifo_count) - 1);
        i_data_out <= i_fifo_mem(to_integer(unsigned(i_fifo_count))-1);
      elsif i_wr_ok = '1' then
        i_fifo_count <= std_logic_vector(unsigned(i_fifo_count) + 1);
        i_fifo_mem <= i_data_in & i_fifo_mem(0 to g_FIFO_SIZE-2);
      end if;
    end if;
  end process;

  i_rd_ok <= i_rd_en and not(i_fifo_empty);

  i_wr_ok <= i_wr_en and not(i_fifo_full);

  i_fifo_empty <= '1' when unsigned(i_fifo_count) = 0 else '0';

  i_fifo_full <= '1' when unsigned(i_fifo_count) = g_FIFO_SIZE else '0';

end architecture rtl;