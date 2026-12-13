library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity VGA_AXI_STREAM_CONTROLER is
	generic(
		g_DATA_WIDTH			: integer range 8 to 32 := 16;
		g_BUFFER_SIZE			: integer range 1 to 32 := 16
	);
	port (
		RD_CLK_i						: in std_logic;
		WR_CLK_i						: in std_logic;
		RST_ASYNC_i					: in std_logic;
		-- AXI_Stream Interface
		tVALID_i						: in std_logic;
		tDATA_i							: in std_logic_vector(g_DATA_WIDTH-1 downto 0);
		tLAST_i							: in std_logic;
		tUSER_i							: in std_logic;
		tREADY_o						: out std_logic;
		-- VGA Interface
		START_IMG_i					: in std_logic;
		DATA_VGA_RED_o			: out std_logic_vector(4 downto 0);
		DATA_VGA_GREEN_o		: out std_logic_vector(5 downto 0);
		DATA_VGA_BLUE_o			: out std_logic_vector(4 downto 0);
		VGA_RD_EN_i					: in std_logic;
		VGA_LAST_PIX_LINE_i	: in std_logic
	);
end entity VGA_AXI_STREAM_CONTROLER;

architecture rtl of VGA_AXI_STREAM_CONTROLER is

	component FIFO_ASYNC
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
	end component;
	
	type T_STATE is (IDLE, WAIT_SYNC, WAIT_NEXT_IMG, IMG_TRANSFER, RESYNC_LINE, FIFO_EMPTY, RESYNC_VGA);
	signal CURRENT_STATE					: T_STATE;
	signal NEXT_STATE							: T_STATE;
-- WR_CLK domain signals
	signal i_tvalid								: std_logic;
	signal i_tdata								: std_logic_vector(15 downto 0);
	signal i_tlast								: std_logic;
	signal i_tuser								: std_logic;
	signal i_tready								: std_logic;
	signal i_data_in_wr						: std_logic_vector(17 downto 0);
	signal i_fifo_full						: std_logic;
	signal i_wr_fifo							: std_logic;
-- RD_CLK domain signals
	signal i_start_img						: std_logic;
	signal i_data_vga_red					: std_logic_vector(4 downto 0);
	signal i_data_vga_green				: std_logic_vector(5 downto 0);
	signal i_data_vga_blue				: std_logic_vector(4 downto 0);
	signal i_vga_rd_en						: std_logic;	
	signal i_fifo_empty						: std_logic;
	signal i_data_out_rd					: std_logic_vector(g_DATA_WIDTH+1 downto 0);
	signal i_rd_tuser							: std_logic;
	signal i_rd_tlast							: std_logic;
	signal i_vga_last_pix_line		: std_logic;
	signal i_cnt_desync_empty			: std_logic_vector(9 downto 0);
	signal i_rd_fifo							: std_logic;
	signal i_data_vga							: std_logic_vector(15 downto 0);
begin

-- WR_CLK domain signals
	i_tvalid		<= tVALID_i;
	i_tdata			<= tDATA_i;	
	i_tlast			<= tLAST_i;	
	i_tuser			<= tUSER_i;	
	
	tREADY_o		<= i_tready;
	
-- RD_CLK domain signals
	i_start_img						<= START_IMG_i;
	i_vga_rd_en						<= VGA_RD_EN_i;				
	i_vga_last_pix_line		<= VGA_LAST_PIX_LINE_i;
	
	DATA_VGA_RED_o				<= i_data_vga_red;	
	DATA_VGA_GREEN_o			<= i_data_vga_green;
	DATA_VGA_BLUE_o				<= i_data_vga_blue;
	
	
	PIX_BUFFER : FIFO_ASYNC
		generic map(
			g_DATA_WIDTH 		=> 18, -- Add tuser and tlast to the data in the fifo
			g_FIFO_SIZE			=> g_BUFFER_SIZE
		);
		port map(
			RD_CLK_i        => RD_CLK_i,
		  WR_CLK_i        => WR_CLK_i,
		  RST_ASYNC_i     => RST_ASYNC_i,
		  RD_EN_RD_i      => i_rd_fifo,
		  DATA_OUT_RD_o   => i_data_out_rd,
		  DATA_IN_WR_i    => i_data_in_wr,
		  WR_EN_WR_i      => i_wr_fifo,
		  FIFO_FULL_WR_o  => i_fifo_full,
		  FIFO_EMPTY_RD_o	=> i_fifo_empty
		);
		
	p_STATE_REG : process(RST_ASYNC_i, RD_CLK_i)
	begin
		if RST_ASYNC_i = '1' then
			CURRENT_STATE <= IDLE;
		elsif rising_edge(RD_CLK_i) then
			CURRENT_STATE <= NEXT_STATE;
		end if;			
	end process STATE_REG;
	
	p_NEXT_STATE : process() -- Remplir la liste de sensibilité
	begin
		NEXT_STATE <= CURRENT_STATE;
		case CURRENT_STATE is
			when IDLE =>
				NEXT_STATE <= WAIT_SYNC;
			when WAIT_SYNC =>
				if i_rd_tuser = '1' then
					NEXT_STATE <= WAIT_NEXT_IMG;
				end if;
			when WAIT_NEXT_IMG =>
				if i_start_img = '1' then
					NEXT_STATE <= IMG_TRANSFER;
				end if;
			when IMG_TRANSFER =>
				if i_fifo_empty = '1' then
					NEXT_STATE <= FIFO_EMPTY;
				elsif i_rd_tuser = '1' then
					NEXT_STATE <= WAIT_NEXT_IMG;
				elsif i_vga_last_pix_line = '0' and i_rd_tlast = '1' then
					NEXT_STATE <= RESYNC_LINE;
				end if;
			when RESYNC_LINE =>
				if i_vga_last_pix_line = '1' then
					NEXT_STATE <= IMG_TRANSFER;
			when FIFO_EMPTY =>
				if i_fifo_empty = '0' then
					NEXT_STATE <= RESYNC_VGA;
				end if;
			when RESYNC_VGA =>
				if i_cnt_desync_empty = (others => '0') then
					NEXT_STATE <= IMG_TRANSFER;
				end if;
			when others =>
				NEXT_STATE <= IDLE;
		end case;				
	end process p_NEXT_STATE;
	
	p_OUTPUTS : process(CURRENT_STATE)
	begin
		case CURRENT_STATE is
			when IDLE =>
			when WAIT_SYNC =>
				i_data_vga <= (others => '0')
				if i_fifo_empty = '1' then
					i_rd_fifo <= '0';
				else
					i_rd_fifo <= '1';
				end if;
			when WAIT_NEXT_IMG =>
				i_data_vga <= (others => '0');
				i_rd_fifo <= '0';
			when IMG_TRANSFER =>
				i_rd_fifo <= i_vga_rd_en;
				i_data_vga <= i_data_out_rd(15 downto 0);
			when RESYNC_LINE =>
				i_rd_fifo <= '0';
				i_data_vga <= (others => '0');
			when FIFO_EMPTY =>
				i_rd_fifo <= '0';
				i_data_vga <= (others => '0');
				i_cnt_desync_empty <= std_logic_vector(unsigned(i_cnt_desync_empty) + 1);
			when RESYNC_VGA =>
				i_data_vga <= (others => '0');
				i_rd_fifo <= '0';
				i_cnt_desync_empty <= std_logic_vector(unsigned(i_cnt_desync_empty) - 1);
			when others =>
				i_data_vga <= (others => '0');
				i_rd_fifo <= '0';
		end case;
	end process p_OUTPUTS;
	
	i_data_vga_red 		<= i_data_vga(15 downto 11);
	i_data_vga_green 	<= i_data_vga(10 downto 5);
	i_data_vga_blue 	<= i_data_vga(4 downto 0);
	
	i_rd_tuser <= i_data_out_rd(17);
	i_rd_tlast <= i_data_out_rd(16);

-- WR_CLK comain
	i_tready <= i_tvalid and not(i_fifo_full);
	
	i_data_in_wr <= i_tuser & i_tlast & i_tdata;	-- transfer of tlast and tuser from wr_clk to rd_clk via the fifo

end architecture rtl;

