NODES = {
  "lb"   => { ip: "192.168.60.10", mem: 1024 },
  "web1" => { ip: "192.168.60.11", mem: 1024 },
  "web2" => { ip: "192.168.60.12", mem: 1024 },
  "db"   => { ip: "192.168.60.13", mem: 1536 },
  "mon"  => { ip: "192.168.60.14", mem: 1536 },
}

Vagrant.configure("2") do |config|
  config.vm.box = "rocky9-local"
  config.vm.synced_folder ".", "/vagrant", disabled: true

  NODES.each do |name, c|
    config.vm.define name do |node|
      node.vm.hostname = name
      node.vm.network "private_network", ip: c[:ip]

      node.vm.provider :libvirt do |lv|
        lv.memory = c[:mem]
        lv.cpus   = 1
	lv.video_type = 'virtio'
      end

      # Provision once, from the last machine, against all of them
      if name == NODES.keys.last
        node.vm.provision "ansible" do |a|
          a.playbook = "ansible/site.yml"
          a.limit    = "all"
          a.compatibility_mode = "2.0"
	  a.groups = { 
            "loadbalancer" => ["lb"],
            "web"          => ["web1", "web2"],
            "database"     => ["db"],
	    "monitoring"   => ["mon"],
          }
          a.vault_password_file = ".vault_pass"
          a.host_vars = NODES.transform_values { |c| { "lab_ip" => c[:ip] } }
        end
      end
    end
  end
end
