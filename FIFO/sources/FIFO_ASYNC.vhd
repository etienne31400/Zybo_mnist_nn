library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.pkg_math_utils.all;

entity FIFO_ASYNC is
  generic(
    g_DATA_WIDTH : integer := 16;
    g_FIFO_SIZE  : integer := 16
  );
  port (
    RD_CLK_i          : in  std_logic;
    WR_CLK_i          : in  std_logic;
    RST_ASYNC_i       : in  std_logic;
    RD_EN_RD_i        : in  std_logic;
    DATA_OUT_RD_o     : out std_logic_vector(g_DATA_WIDTH-1 downto 0);
    DATA_IN_WR_i      : in  std_logic_vector(g_DATA_WIDTH-1 downto 0);
    WR_EN_WR_i        : in  std_logic;
    FIFO_FULL_WR_o    : out std_logic;
    FIFO_EMPTY_RD_o   : out std_logic
  );
end entity;

architecture rtl of FIFO_ASYNC is
  type t_fifo_mem is array (0 to g_FIFO_SIZE-1) of std_logic_vector(g_DATA_WIDTH-1 downto 0);
  signal i_fifo_mem             : t_fifo_mem := (others => (others => '0')); -- dual port ram

-- WR_CLK domain signals (_wr)
  signal i_wr_en_wr             : std_logic;
  signal i_wr_ptr_bin_wr        : std_logic_vector(log2(g_FIFO_SIZE) downto 0);
  signal i_wr_ptr_gray_wr       : std_logic_vector(log2(g_FIFO_SIZE) downto 0);
	signal i_wr_ptr_gray_reg_wr   : std_logic_vector(log2(g_FIFO_SIZE) downto 0);
  signal i_rd_ptr_gray_meta_wr  : std_logic_vector(log2(g_FIFO_SIZE) downto 0); -- CDC rd -> wr
	signal i_rd_ptr_gray_sync_wr  : std_logic_vector(log2(g_FIFO_SIZE) downto 0); -- CDC rd -> wr
  signal i_data_in_wr           : std_logic_vector(g_DATA_WIDTH-1 downto 0);
  signal i_fifo_full_wr         : std_logic;

-- RD_CLK domain signals (_rd)
  signal i_rd_en_rd             : std_logic;
  signal i_rd_ptr_bin_rd        : std_logic_vector(log2(g_FIFO_SIZE) downto 0);
  signal i_rd_ptr_gray_rd       : std_logic_vector(log2(g_FIFO_SIZE) downto 0);
	signal i_rd_ptr_gray_reg_rd   : std_logic_vector(log2(g_FIFO_SIZE) downto 0);
  signal i_wr_ptr_gray_meta_rd  : std_logic_vector(log2(g_FIFO_SIZE) downto 0); -- CDC wr -> rd
	signal i_wr_ptr_gray_sync_rd  : std_logic_vector(log2(g_FIFO_SIZE) downto 0); -- CDC wr -> rd
  signal i_data_out_rd          : std_logic_vector(g_DATA_WIDTH-1 downto 0);
  signal i_fifo_empty_rd        : std_logic;

begin

  DATA_OUT_RD_o     <= i_data_out_rd;
  FIFO_FULL_WR_o    <= i_fifo_full_wr;
  FIFO_EMPTY_RD_o   <= i_fifo_empty_rd;

  i_data_in_wr      <= DATA_IN_WR_i;
  i_wr_en_wr        <= WR_EN_WR_i;
  i_rd_en_rd        <= RD_EN_RD_i;


-- code gray on pointers for data coherence
  i_rd_ptr_gray_rd(log2(g_FIFO_SIZE)) <= i_rd_ptr_bin_rd(log2(g_FIFO_SIZE));
  i_wr_ptr_gray_wr(log2(g_FIFO_SIZE)) <= i_wr_ptr_bin_wr(log2(g_FIFO_SIZE));

code_gray_generate : for i in 0 to log2(g_FIFO_SIZE)-1 generate
  i_rd_ptr_gray_rd(i) <= i_rd_ptr_bin_rd(i+1) xor i_rd_ptr_bin_rd(i);
  i_wr_ptr_gray_wr(i) <= i_wr_ptr_bin_wr(i+1) xor i_wr_ptr_bin_wr(i);
end generate;


  wr_proc : process(WR_CLK_i, RST_ASYNC_i)
  begin
    if RST_ASYNC_i = '1' then
      i_wr_ptr_bin_wr <= (others => '0');
			i_wr_ptr_gray_reg_wr <= (others => '0');
      -- metastability protection
      i_rd_ptr_gray_meta_wr <= (others => '0');
      i_rd_ptr_gray_sync_wr <= (others => '0');
    elsif rising_edge(WR_CLK_i) then
			i_wr_ptr_gray_reg_wr <= i_wr_ptr_gray_wr;
      -- metastability protection
      i_rd_ptr_gray_meta_wr <= i_rd_ptr_gray_reg_rd;
      i_rd_ptr_gray_sync_wr <= i_rd_ptr_gray_meta_wr;
      if i_wr_en_wr = '1' and i_fifo_full_wr = '0' then
        if to_integer(unsigned(i_wr_ptr_bin_wr)) >= 2*g_FIFO_SIZE-1 then
          i_wr_ptr_bin_wr <= (others => '0');
        else
          i_wr_ptr_bin_wr <= std_logic_vector(unsigned(i_wr_ptr_bin_wr) + 1);
        end if;
      end if;
    end if;
  end process;
	
-- Separate process for BRAM inference
	mem_wr_proc : process(WR_CLK_i)
	begin
		if rising_edge(WR_CLK_i) then
			if i_wr_en_wr = '1' and i_fifo_full_wr = '0' then
				i_fifo_mem(to_integer(unsigned(i_wr_ptr_bin_wr(log2(g_FIFO_SIZE)-1 downto 0)))) <= i_data_in_wr;
			end if;
		end if;
	end process;

  rd_proc : process(RD_CLK_i, RST_ASYNC_i)
  begin
    if RST_ASYNC_i = '1' then
      i_rd_ptr_bin_rd <= (others => '0');
			i_rd_ptr_gray_reg_rd <= (others => '0');
      -- metastability protection
      i_wr_ptr_gray_meta_rd <= (others => '0');
      i_wr_ptr_gray_sync_rd <= (others => '0');
    elsif rising_edge(RD_CLK_i) then
			i_rd_ptr_gray_reg_rd <= i_rd_ptr_gray_rd;
      -- metastability protection
      i_wr_ptr_gray_meta_rd <= i_wr_ptr_gray_reg_wr;
      i_wr_ptr_gray_sync_rd <= i_wr_ptr_gray_meta_rd;
      if i_rd_en_rd = '1' and i_fifo_empty_rd = '0' then
        if to_integer(unsigned(i_rd_ptr_bin_rd)) >= 2*g_FIFO_SIZE-1 then
          i_rd_ptr_bin_rd <= (others => '0');
        else
          i_rd_ptr_bin_rd <= std_logic_vector(unsigned(i_rd_ptr_bin_rd) + 1);
        end if;
      end if;
    end if;
  end process;

-- Separate process for BRAM inference
	mem_rd_proc : process(RD_CLK_i)
	begin
		if rising_edge(RD_CLK_i) then
			if i_rd_en_rd = '1' and i_fifo_empty_rd = '0' then
				i_data_out_rd <= i_fifo_mem(to_integer(unsigned(i_rd_ptr_bin_rd(log2(g_FIFO_SIZE)-1 downto 0))));
			end if;
		end if;
	end process;

  i_fifo_empty_rd <= '1' when i_wr_ptr_gray_sync_rd = i_rd_ptr_gray_rd else '0';

  i_fifo_full_wr <= '1' when i_wr_ptr_gray_wr = (not i_rd_ptr_gray_sync_wr(log2(g_FIFO_SIZE) downto log2(g_FIFO_SIZE)-1)) & i_rd_ptr_gray_sync_wr(log2(g_FIFO_SIZE)-2 downto 0) else '0';

end architecture rtl;