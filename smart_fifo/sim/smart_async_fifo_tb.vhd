library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity smart_async_fifo_tb is
end entity smart_async_fifo_tb;

architecture sim of smart_async_fifo_tb is
  constant WR_PERIOD  : time     := 10 ns;
  constant RD_PERIOD  : time     := 17 ns;
  constant DATA_WIDTH : positive := 8;
  constant ADDR_WIDTH : positive := 5;

  signal wr_clk, rd_clk : std_logic := '0';
  signal rst_n          : std_logic := '0';
  signal wr_en, rd_en   : std_logic := '0';
  signal wr_data, rd_data : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal full, empty, rd_valid, ai_warning : std_logic;
  signal ai_score       : std_logic_vector(9 downto 0);

  signal wr_mode, rd_mode : integer := 0;
  signal wr_seq     : unsigned(DATA_WIDTH-1 downto 0) := (others => '0');
  signal wr_count   : integer := 0;
  signal rd_ok_cnt  : integer := 0;
  signal rd_err_cnt : integer := 0;
  signal sim_done   : boolean := false;
begin
  p_wr_clk : process
  begin
    while not sim_done loop
      wr_clk <= '0'; wait for WR_PERIOD / 2;
      wr_clk <= '1'; wait for WR_PERIOD / 2;
    end loop;
    wait;
  end process p_wr_clk;

  p_rd_clk : process
  begin
    wait for 3 ns;
    while not sim_done loop
      rd_clk <= '0'; wait for RD_PERIOD / 2;
      rd_clk <= '1'; wait for RD_PERIOD / 2;
    end loop;
    wait;
  end process p_rd_clk;

  dut : entity work.smart_async_fifo_top
    generic map (DATA_WIDTH => DATA_WIDTH, ADDR_WIDTH => ADDR_WIDTH)
    port map (
      rst_n => rst_n,
      wr_clk => wr_clk, wr_en => wr_en, wr_data => wr_data,
      full => full, ai_warning => ai_warning, ai_score => ai_score,
      rd_clk => rd_clk, rd_en => rd_en, rd_data => rd_data,
      rd_valid => rd_valid, empty => empty);

  wr_data <= std_logic_vector(wr_seq);

  p_producer : process (wr_clk)
    variable c : natural := 0;
  begin
    if rising_edge(wr_clk) then
      if wr_en = '1' and full = '0' then
        wr_seq   <= wr_seq + 1;
        wr_count <= wr_count + 1;
      end if;
      case wr_mode is
        when 1 =>
          if (c mod 4) = 0 then wr_en <= '1'; else wr_en <= '0'; end if;
        when 2 =>
          wr_en <= '1';
        when others =>
          wr_en <= '0';
      end case;
      c := c + 1;
    end if;
  end process p_producer;

  p_consumer : process (rd_clk)
    variable c : natural := 0;
  begin
    if rising_edge(rd_clk) then
      case rd_mode is
        when 1 =>
          rd_en <= '1';
        when 2 =>
          if (c mod 4) = 0 then rd_en <= '1'; else rd_en <= '0'; end if;
        when others =>
          rd_en <= '0';
      end case;
      c := c + 1;
    end if;
  end process p_consumer;

  p_checker : process (rd_clk)
    variable expected : unsigned(DATA_WIDTH-1 downto 0) := (others => '0');
    variable n_ok, n_err : natural := 0;
  begin
    if rising_edge(rd_clk) then
      if rd_valid = '1' then
        if rd_data = std_logic_vector(expected) then
          n_ok := n_ok + 1;
        else
          n_err := n_err + 1;
          report "ERREUR DONNEE : recu " & integer'image(to_integer(unsigned(rd_data))) &
                 " attendu " & integer'image(to_integer(expected)) severity error;
        end if;
        expected := expected + 1;
      end if;
      rd_ok_cnt  <= n_ok;
      rd_err_cnt <= n_err;
    end if;
  end process p_checker;

  p_stim : process
    variable t_warn, t_full : time := 0 ns;
  begin
    rst_n <= '0';
    wait for 100 ns;
    rst_n <= '1';
    wait for 100 ns;

    report "PHASE 1 : trafic nominal, aucune alerte attendue" severity note;
    wr_mode <= 1; rd_mode <= 1;
    wait for 5 us;
    assert ai_warning = '0' report "ECHEC phase 1 : fausse alarme" severity error;

    report "PHASE 2 : rafale d'ecriture, lecteur lent" severity note;
    wr_mode <= 2; rd_mode <= 2;
    wait until ai_warning = '1' for 10 us;
    assert ai_warning = '1' report "ECHEC phase 2 : pas d'alerte" severity error;
    t_warn := now;
    assert full = '0' report "ECHEC phase 2 : alerte arrivee apres full" severity error;
    wait until full = '1' for 10 us;
    t_full := now;
    assert full = '1' report "ECHEC phase 2 : la FIFO n'est jamais pleine" severity error;
    report "Avance de l'alerte sur full = " & time'image(t_full - t_warn) severity note;
    assert (t_full - t_warn) >= 100 ns
      report "ECHEC : avance de l'alerte insuffisante (< 100 ns)" severity error;

    report "PHASE 3 : saturation, ecritures refusees (verification d'integrite)" severity note;
    wait for 2 us;
    assert ai_warning = '1' report "ECHEC phase 3 : alerte retombee alors que la FIFO sature" severity error;

    report "PHASE 4 : vidage" severity note;
    wr_mode <= 0; rd_mode <= 1;
    wait until ai_warning = '0' for 5 us;
    assert ai_warning = '0' report "ECHEC phase 4 : alerte non retombee" severity error;
    wait until empty = '1' for 5 us;
    assert empty = '1' report "ECHEC phase 4 : FIFO non videe" severity error;
    wait for 1 us;

    assert rd_err_cnt = 0 report "ECHEC : donnees corrompues" severity error;
    assert rd_ok_cnt = wr_count
      report "ECHEC : mots lus (" & integer'image(rd_ok_cnt) & ") /= mots ecrits (" &
             integer'image(wr_count) & ")" severity error;
    report "FIN DE SIMULATION : ecrits=" & integer'image(wr_count) &
           " lus=" & integer'image(rd_ok_cnt) &
           " erreurs=" & integer'image(rd_err_cnt) severity note;
    sim_done <= true;
    wait;
  end process p_stim;
end architecture sim;
