library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity mult_filter is
Generic ( G_WIDTH : integer := 640 );
Port (
clk             : in STD_LOGIC;
reset           : in STD_LOGIC;

    s_axis_tdata    : in  STD_LOGIC_VECTOR(7 downto 0);
    s_axis_tvalid   : in  STD_LOGIC;
    s_axis_tlast    : in  STD_LOGIC;
    s_axis_tuser    : in  STD_LOGIC;
    s_axis_tready   : out STD_LOGIC;
    
    m_axis_tdata    : out STD_LOGIC_VECTOR(7 downto 0);
    m_axis_tvalid   : out STD_LOGIC;
    m_axis_tlast    : out STD_LOGIC;
    m_axis_tuser    : out STD_LOGIC;
    m_axis_tready   : in  STD_LOGIC
);


end mult_filter;

architecture Behavioral of mult_filter is
signal valid_pipe  : std_logic_vector(1 downto 0) := (others => '0');
signal last_pipe   : std_logic_vector(1 downto 0) := (others => '0');
signal user_pipe   : std_logic_vector(1 downto 0) := (others => '0');
signal bypass_pipe : std_logic_vector(1 downto 0) := (others => '0');

type delay_pipe_t is array (0 to 1) of std_logic_vector(7 downto 0);
signal raw_data_pipe : delay_pipe_t := (others => (others => '0'));

signal byte_cnt : unsigned(15 downto 0) := (others => '0');
signal mult_val : unsigned(8 downto 0) := (others => '0');


begin
s_axis_tready <= m_axis_tready;

process(clk)
begin
    if rising_edge(clk) then
        if reset = '0' then
            valid_pipe <= (others => '0');
            byte_cnt <= (others => '0');
        elsif m_axis_tready = '1' then
            
            -- STAGE 1
            valid_pipe(0)    <= s_axis_tvalid;
            last_pipe(0)     <= s_axis_tlast;
            user_pipe(0)     <= s_axis_tuser;
            raw_data_pipe(0) <= s_axis_tdata;
            
            if s_axis_tvalid = '1' then
                if byte_cnt < 4 then
                    bypass_pipe(0) <= '1';
                else
                    bypass_pipe(0) <= '0';
                    -- Pikselleri 2 ile carp (Sola 1 kaydir)
                    mult_val <= resize(unsigned(s_axis_tdata), 9) sll 1;
                end if;
                
                if s_axis_tlast = '1' then byte_cnt <= (others => '0');
                else byte_cnt <= byte_cnt + 1; end if;
            end if;
            
            -- STAGE 2
            valid_pipe(1)    <= valid_pipe(0);
            last_pipe(1)     <= last_pipe(0);
            user_pipe(1)     <= user_pipe(0);
            bypass_pipe(1)   <= bypass_pipe(0);
            raw_data_pipe(1) <= raw_data_pipe(0);
            
        end if;
    end if;
end process;

m_axis_tvalid <= valid_pipe(1);
m_axis_tlast  <= last_pipe(1);
m_axis_tuser  <= user_pipe(1);

-- Saturation (255'i asmasini engelle)
m_axis_tdata <= raw_data_pipe(1) when bypass_pipe(1) = '1' else
                x"FF" when mult_val > 255 else
                std_logic_vector(mult_val(7 downto 0));


end Behavioral;