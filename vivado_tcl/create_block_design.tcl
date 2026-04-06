# ============================================================
# CNN Accelerator Block Design - Vivado Tcl Script
# Board: PYNQ-Z2 (Zynq-7020)
# Usage: source this file in Vivado Tcl Console
# ============================================================

# Set board part (must have PYNQ-Z2 board files installed)
set_property BOARD_PART tul.com.tw:pynq-z2:part0:1.0 [current_project]

# Create block design
create_bd_design "cnn_system_v2"

# Add Zynq PS with board automation
create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 processing_system7_0
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 -config {make_external "FIXED_IO, DDR" Master "Disable" Slave "Disable"} [get_bd_cells processing_system7_0]

# Enable HP0, GP0, and set clock to 100MHz
set_property -dict [list \
    CONFIG.PCW_USE_S_AXI_HP0 {1} \
    CONFIG.PCW_USE_M_AXI_GP0 {1} \
    CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {100} \
] [get_bd_cells processing_system7_0]

# Add AXI DMA (no Scatter Gather)
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_dma:7.1 axi_dma_0
set_property -dict [list \
    CONFIG.c_include_sg {0} \
    CONFIG.c_sg_include_stscntrl_strm {0} \
] [get_bd_cells axi_dma_0]

# Add CNN Accelerator IP
create_bd_cell -type ip -vlnv xilinx.com:user:v2_cnn_top:1.0 v2_cnn_top_0

# Connect AXI-Stream: DMA → CNN (pixel data)
connect_bd_intf_net [get_bd_intf_pins axi_dma_0/M_AXIS_MM2S] [get_bd_intf_pins v2_cnn_top_0/s_axis]

# Connect AXI-Stream: CNN → DMA (results)
connect_bd_intf_net [get_bd_intf_pins v2_cnn_top_0/m_axis] [get_bd_intf_pins axi_dma_0/S_AXIS_S2MM]

# Connect AXI-Lite: Zynq GP0 → DMA control
apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config { \
    Clk_master {Auto} Clk_slave {Auto} Clk_xbar {Auto} \
    Master {/processing_system7_0/M_AXI_GP0} \
    Slave {/axi_dma_0/S_AXI_LITE} \
    intc_ip {New AXI Interconnect} master_apm {0} \
} [get_bd_intf_pins axi_dma_0/S_AXI_LITE]

# Connect AXI-Lite: Zynq GP0 → CNN control
apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config { \
    Clk_master {Auto} Clk_slave {Auto} Clk_xbar {Auto} \
    Master {/processing_system7_0/M_AXI_GP0} \
    Slave {/v2_cnn_top_0/s_axi_lite} \
    intc_ip {/ps7_0_axi_periph} master_apm {0} \
} [get_bd_intf_pins v2_cnn_top_0/s_axi_lite]

# Connect DMA memory read → Zynq HP0
apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config { \
    Clk_master {Auto} Clk_slave {Auto} Clk_xbar {Auto} \
    Master {/axi_dma_0/M_AXI_MM2S} \
    Slave {/processing_system7_0/S_AXI_HP0} \
    intc_ip {New AXI Interconnect} master_apm {0} \
} [get_bd_intf_pins processing_system7_0/S_AXI_HP0]

# Connect DMA memory write → Zynq HP0
apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config { \
    Clk_master {Auto} Clk_slave {/processing_system7_0/FCLK_CLK0} \
    Clk_xbar {/processing_system7_0/FCLK_CLK0} \
    Master {/axi_dma_0/M_AXI_S2MM} \
    Slave {/processing_system7_0/S_AXI_HP0} \
    intc_ip {/axi_mem_intercon} master_apm {0} \
} [get_bd_intf_pins axi_dma_0/M_AXI_S2MM]

# Assign addresses
assign_bd_address

# Validate design
validate_bd_design

# Create wrapper
make_wrapper -files [get_files cnn_system_v2.bd] -top
add_files -norecurse [glob [get_property DIRECTORY [current_project]]/[get_property NAME [current_project]].srcs/sources_1/bd/cnn_system_v2/hdl/*_wrapper.v]
set_property top cnn_system_v2_wrapper [current_fileset]
update_compile_order -fileset sources_1

puts "Block design created successfully! Run 'Generate Bitstream' to build."
