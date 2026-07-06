library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tpg_controller is
    port (
        clk             : in  std_logic;
        rst_n           : in  std_logic;
        
        i_width         : in  unsigned(15 downto 0);
        i_height        : in  unsigned(15 downto 0);
        
        m_axi_awaddr    : out std_logic_vector(7 downto 0);
        m_axi_awvalid   : out std_logic;
        m_axi_awready   : in  std_logic;
        
        m_axi_wdata     : out std_logic_vector(31 downto 0);
        m_axi_wstrb     : out std_logic_vector(3 downto 0);
        m_axi_wvalid    : out std_logic;
        m_axi_wready    : in  std_logic;
        
        m_axi_bresp     : in  std_logic_vector(1 downto 0);
        m_axi_bvalid    : in  std_logic;
        m_axi_bready    : out std_logic;
        
        m_axi_araddr    : out std_logic_vector(7 downto 0);
        m_axi_arvalid   : out std_logic;
        m_axi_arready   : in  std_logic;
        m_axi_rdata     : in  std_logic_vector(31 downto 0);
        m_axi_rresp     : in  std_logic_vector(1 downto 0);
        m_axi_rvalid    : in  std_logic;
        m_axi_rready    : out std_logic
    );
end tpg_controller;

architecture Behavioral of tpg_controller is

    constant REG_COUNT : integer := 8;
    type reg_addr_type is array (0 to REG_COUNT-1) of std_logic_vector(7 downto 0);
    
    constant ADDR_ARRAY : reg_addr_type := (
        x"10", x"18", x"40", x"20",
        x"28", x"38", x"78", x"00"
    );

    type state_type is (IDLE, WAIT_FIFO, SEND_ADDR, SEND_DATA, WAIT_RESP, DONE);
    signal state : state_type := IDLE;
    signal reg_index : integer range 0 to REG_COUNT := 0;
    
    -- GERÇEK DONANIM GEC?KMES?: 125 MHz clock için tam 1 saniye bekleme süresi.
    -- Sinyal tan?mlamas?nda range belirterek sentezleyicinin (Vivado) optimize etmesini sa?l?yoruz.
    constant DELAY_MAX : integer := 200000;
    signal delay_cnt : integer range 0 to DELAY_MAX := 0; 

    -- 'U' hatas?n? önlemek için ba?lang?ç de?erleri '0' atand?
    signal awvalid_int : std_logic := '0';
    signal wvalid_int  : std_logic := '0';
    signal bready_int  : std_logic := '0';
    
    signal safe_height : unsigned(15 downto 0) := (others => '0');
    signal safe_width : unsigned(15 downto 0) := (others => '0');
    
    signal rst_n_meta : std_logic := '0';
    signal rst_n_sync : std_logic := '0';
        
begin

    -- F?Z?KSEL ÇIKI?LARA SADECE BURADAN ATAMA YAPILIR (Multiple Drivers Önlemi)
    m_axi_awvalid <= awvalid_int;
    m_axi_wvalid  <= wvalid_int;
    m_axi_bready  <= bready_int;

    m_axi_araddr  <= x"00";
    m_axi_arvalid <= '0';
    m_axi_rready  <= '0';
    m_axi_wstrb   <= x"F"; 

    process(clk)
    begin
        if rising_edge(clk) then
            rst_n_meta <= rst_n;
            rst_n_sync <= rst_n_meta;
            if rst_n_sync = '0' then
                state <= IDLE;
                reg_index <= 0;
                delay_cnt <= 0;
                -- Process içinde portlara de?il, SADECE dahili sinyallere atama yap?yoruz
                awvalid_int <= '0'; 
                wvalid_int  <= '0';
                bready_int  <= '0';
                safe_height <= i_height;
                safe_width <= i_width;
            else
                case state is
                    when IDLE =>
                        -- V-TPG IP'sinin tam olarak uyanmas? için büyük gecikme
                        state <= WAIT_FIFO;
                        delay_cnt <= 0;
                    when WAIT_FIFO =>
                        if delay_cnt = DELAY_MAX then
                            state <= SEND_ADDR;
                            reg_index <= 0;
                        else
                            delay_cnt <= delay_cnt + 1;
                        end if;
                    
                    
                    when SEND_ADDR =>
                        awvalid_int  <= '1';
                        m_axi_awaddr <= ADDR_ARRAY(reg_index);
                        
                        if m_axi_awready = '1' and awvalid_int = '1' then
                            awvalid_int <= '0';
                            state <= SEND_DATA;
                        end if;

                    when SEND_DATA =>
                        wvalid_int <= '1';
                        
                        case reg_index is
                            when 0 => m_axi_wdata <= std_logic_vector(resize(i_height, 32)); 
                            when 1 => m_axi_wdata <= std_logic_vector(resize(i_width, 32));  
                            when 2 => m_axi_wdata <= x"00000002"; 
                            when 3 => m_axi_wdata <= x"00000009"; 
                            when 4 => m_axi_wdata <= x"00000001"; 
                            when 5 => m_axi_wdata <= x"00000003"; 
                            when 6 => m_axi_wdata <= std_logic_vector(to_unsigned(50, 32)); 
                            when 7 => m_axi_wdata <= x"00000081"; 
                            when others => m_axi_wdata <= (others => '0');
                        end case;
                        
                        if m_axi_wready = '1' and wvalid_int = '1' then
                            wvalid_int <= '0';
                            state <= WAIT_RESP;
                        end if;

                    when WAIT_RESP =>
                        bready_int <= '1';
                        
                        if m_axi_bvalid = '1' and bready_int = '1' then
                            bready_int <= '0';
                            
                            if reg_index = REG_COUNT - 1 then
                                state <= DONE;
                            else
                                reg_index <= reg_index + 1;
                                state <= SEND_ADDR;
                            end if;
                        end if;

                    when DONE =>
                        awvalid_int <= '0';
                        wvalid_int  <= '0';
                        bready_int  <= '0';

                end case;
            end if;
        end if;
    end process;

end Behavioral;