library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity VGA_MODULE is
	generic (
		g_PIX_LINE			: integer range 0 to 2000 := 800; -- number of pixels by line (total, blanking included)
		g_LINE_IMG			: integer range 0 to 2000 := 525; -- number of line by image (total, blanking included)
		g_HSYNC_LENGTH		: integer range 0 to 200 := 96; -- HSYNC signal length
		g_VSYNC_LENGTH		: integer range 0 to 200 := 2; -- VSYNC signal length
		g_HOR_BACK_PORCH	: integer range 0 to 100 := 48; -- horizontal back porch
		g_HOR_FRONT_PORCH	: integer range 0 to 100 := 16; -- horizontal front porch
		g_VERT_BACK_PORCH	: integer range 0 to 100 := 33; -- vertical back porch
		g_VERT_FRONT_PORCH	: integer range 0 to 100 := 10 -- vertical front porch
	);
	port (
		CLK_25MHz_i			: in std_logic;	-- 25MHz clock for 60Hz display
		SYNC_RST_i			: in std_logic;	-- synchronous reset, active low
		RED_IN_i			: in std_logic_vector(4 downto 0);
		GREEN_IN_i			: in std_logic_vector(5 downto 0);
		BLUE_IN_i			: in std_logic_vector(4 downto 0);
		RD_EN_o				: out std_logic;
		START_IMG_o			: out std_logic;
		RED_VAL_o			: out std_logic_vector(4 downto 0);	-- current pixel red value
		GREEN_VAL_o			: out std_logic_vector(5 downto 0);	-- current pixel green value
		BLUE_VAL_o			: out std_logic_vector(4 downto 0);	-- current pixel blue value
		HSYNC_o				: out std_logic;	-- HSYNC signal (active low)
		VSYNC_o				: out std_logic;	-- VSYNC signal (active low)
		TEST_LED_o          : out std_logic     -- Test clk led
	);
end entity VGA_MODULE;


architecture rtl of VGA_MODULE is
	-- Derived timings (640x480 with default generics)
	-- Line layout : | active | front porch | sync | back porch |
	constant c_H_ACTIVE		: integer := g_PIX_LINE - g_HOR_FRONT_PORCH - g_HSYNC_LENGTH - g_HOR_BACK_PORCH;	-- 640
	constant c_V_ACTIVE		: integer := g_LINE_IMG - g_VERT_FRONT_PORCH - g_VSYNC_LENGTH - g_VERT_BACK_PORCH;	-- 480
	constant c_HSYNC_START	: integer := c_H_ACTIVE + g_HOR_FRONT_PORCH;	-- 656
	constant c_HSYNC_END	: integer := c_HSYNC_START + g_HSYNC_LENGTH;	-- 752
	constant c_VSYNC_START	: integer := c_V_ACTIVE + g_VERT_FRONT_PORCH;	-- 490
	constant c_VSYNC_END	: integer := c_VSYNC_START + g_VSYNC_LENGTH;	-- 492

	signal i_cnt_horizontal	: integer range 0 to g_PIX_LINE-1 := 0;
	signal i_cnt_vertical	: integer range 0 to g_LINE_IMG-1 := 0;
	signal led_counter		: unsigned(24 downto 0) := (others => '0');
	signal i_red_val		: std_logic_vector(4 downto 0);
	signal i_green_val		: std_logic_vector(5 downto 0);
	signal i_blue_val		: std_logic_vector(4 downto 0);
	signal i_red_in			: std_logic_vector(4 downto 0);
	signal i_green_in		: std_logic_vector(5 downto 0);
	signal i_blue_in		: std_logic_vector(4 downto 0);
	signal i_rd_en			: std_logic;
	signal i_hsync			: std_logic;
	signal i_hsync_r		: std_logic;
	signal i_hsync_rr		: std_logic;
	signal i_vsync			: std_logic;
	signal i_vsync_r		: std_logic;
	signal i_vsync_rr		: std_logic;
	signal i_first_line		: std_logic;
	signal i_first_col		: std_logic;
	signal i_rd_en_r		: std_logic;
begin

	TEST_LED_o 		<= led_counter(24);
	RED_VAL_o		<= i_red_val;
	GREEN_VAL_o	    <= i_green_val;
	BLUE_VAL_o	    <= i_blue_val;
	HSYNC_o		    <= i_hsync_rr;
	VSYNC_o		    <= i_vsync_rr;
	START_IMG_o		<= i_start_img;
	RD_EN_o			<= i_rd_en;
	
	i_red_in		<= RED_IN_i;
	i_green_in		<= GREEN_IN_i;
	i_blue_in		<= BLUE_IN_i;

-- Horizontal / vertical counters
process(CLK_25MHz_i)
begin
	if rising_edge(CLK_25MHz_i) then
		if SYNC_RST_i = '0' then
			i_cnt_horizontal <= 0;
			i_cnt_vertical   <= 0;
		else
			if i_cnt_horizontal = g_PIX_LINE-1 then
				i_cnt_horizontal <= 0;
				-- vertical counter only moves at the end of a line
				if i_cnt_vertical = g_LINE_IMG-1 then
					i_cnt_vertical <= 0;
				else
					i_cnt_vertical <= i_cnt_vertical + 1;
				end if;
			else
				i_cnt_horizontal <= i_cnt_horizontal + 1;
			end if;
		end if;
	end if;
end process;

i_first_line <= '1' when i_cnt_vertical = 0 else '0';

i_first_col <= '1' when i_cnt_horizontal = 0 else '0';

-- 3 cycle latency from counters to output
process(CLK_25MHz_i)
begin
	if rising_edge(CLK_25MHz_i) then
		if SYNC_RST_i = '0' then
			i_hsync     <= '1';
			i_vsync     <= '1';
			i_hsync_r   <= '1';
			i_vsync_r   <= '1';
			i_hsync_rr  <= '1';
			i_vsync_rr  <= '1';
			i_rd_en_r	<= '0';
			i_red_val   <= (others => '0');
			i_green_val <= (others => '0');
			i_blue_val  <= (others => '0');
			i_rd_en		<= '0';
			i_start_img <= '0';
		else
			i_hsync_r   <= i_hsync;
			i_vsync_r   <= i_vsync;
			i_hsync_rr  <= i_hsync_r;
			i_vsync_rr  <= i_vsync_r;
			i_rd_en_r	<= i_rd_en;
			i_start_img <= i_first_col and i_first_line;
			if i_cnt_horizontal >= c_HSYNC_START and i_cnt_horizontal < c_HSYNC_END then
				i_hsync <= '0';
			else
				i_hsync <= '1';
			end if;

			if i_cnt_vertical >= c_VSYNC_START and i_cnt_vertical < c_VSYNC_END then
				i_vsync <= '0';
			else
				i_vsync <= '1';
			end if;

			if i_cnt_horizontal < c_H_ACTIVE and i_cnt_vertical < c_V_ACTIVE then
				i_rd_en <= '1';
			else
				i_rd_en <= '0';
			end if;
			
			if i_rd_en_r = '1' then
				i_red_val <= i_red_in;
				i_green_val <= i_green_in;
				i_blue_val <= i_blue_in;
			else
				i_red_val <= (others => '0');
				i_green_val <= (others => '0');
				i_blue_val <= (others => '0');
			end if;
		end if;
	end if;
end process;

-- LED blink counter (~0.75 Hz at 25 MHz)
process(CLK_25MHz_i)
begin
	if rising_edge(CLK_25MHz_i) then
		led_counter <= led_counter + 1;
	end if;
end process;

end architecture rtl;
